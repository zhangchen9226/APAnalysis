import Foundation
import CryptoKit

enum SourceTraceGatewayError: LocalizedError, Equatable {
    case missingToken
    case invalidURL
    case httpStatus(Int)
    case unauthorized
    case unprocessable
    case rateLimited
    case serviceUnavailable
    case providerUnavailable
    case timeout
    case decodingFailed
    case oversizedResponse
    case invalidArtifact(SourceTraceValidationError)
    case unknownSchema(Int)

    var errorDescription: String? {
        // 绝不包含 token 或响应正文
        switch self {
        case .missingToken:
            return "尚未配置溯源服务令牌。"
        case .invalidURL:
            return "溯源服务地址无效。"
        case .httpStatus(let code):
            return "溯源服务请求失败（HTTP \(code)）。"
        case .unauthorized:
            return "溯源服务鉴权失败，请重新登录。"
        case .unprocessable:
            return "溯源请求字段不合法。"
        case .rateLimited:
            return "溯源请求过于频繁，请稍后重试。"
        case .serviceUnavailable:
            return "溯源服务暂时不可用。"
        case .providerUnavailable:
            return "搜索或抓取服务暂不可用。"
        case .timeout:
            return "溯源请求超时，请稍后重试。"
        case .decodingFailed:
            return "溯源返回内容无法解析。"
        case .oversizedResponse:
            return "溯源返回内容过大，已拒绝。"
        case .invalidArtifact:
            return "溯源返回证据未通过本地校验。"
        case .unknownSchema(let version):
            return "溯源返回不受支持的 schema 版本（\(version)）。"
        }
    }
}

/// 溯源请求：只编码白名单字段（题干哈希 + 查询片段 + 选项）。
struct SourceTraceGatewayRequest: Encodable, Equatable {
    var schemaVersion: Int = 2
    var clientRequestId: String = UUID().uuidString
    var stemHash: String
    var queryFragments: [String]
    var options: [String]?
    var subtype: String = "cloze"
    var locale: String = "zh-CN"

    /// 从题干构造最小请求：不含用户答案、理由、标签、图片与记录 UUID。
    static func make(stem: String, options: [String], correctAnswer: String?) -> SourceTraceGatewayRequest {
        let normalized = SourceQueryBuilder.normalizedText(stem)
        let normalizedOptions = options.map(SourceQueryBuilder.normalizedText)
        let fingerprint = ([normalized] + normalizedOptions).joined(separator: "\u{1F}")
        let hash = SHA256.hash(data: Data(fingerprint.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        let correctOptionText: String? = correctAnswer.flatMap { answer in
            guard let scalar = answer.uppercased().unicodeScalars.first else { return nil }
            let index = Int(scalar.value) - 65
            return options.indices.contains(index) ? options[index] : nil
        }
        var fragments = SourceQueryBuilder.fragments(
            from: String(stem.prefix(4_000)),
            correctOption: correctOptionText
        )
        .map { String($0.prefix(120)) }
        .filter { $0.count >= 4 }
        if fragments.isEmpty {
            let fallback = String(normalized.prefix(120))
            if fallback.count >= 4 { fragments = [fallback] }
        }
        return SourceTraceGatewayRequest(
            stemHash: hash,
            queryFragments: Array(fragments.prefix(6)),
            options: options.isEmpty ? nil : Array(options.prefix(5)).map { String($0.prefix(256)) }
        )
    }
}

/// App 与受控后端之间的 HTTP 客户端：25s 超时、96 KiB 响应上限、幂等键、本地校验。
final class SourceTraceGateway {
    private let baseURL: URL
    private let token: String
    private let session: URLSession
    private let maxResponseBytes = 96 * 1024

    init(baseURL: URL, token: String, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.token = token
        self.session = session
    }

    func trace(_ request: SourceTraceGatewayRequest) async throws -> SourceTraceArtifactV2 {
        guard !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SourceTraceGatewayError.missingToken
        }
        let url = baseURL
            .appendingPathComponent("v2")
            .appendingPathComponent("source-traces")

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.timeoutInterval = 25
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue(request.clientRequestId, forHTTPHeaderField: "Idempotency-Key")
        urlRequest.httpBody = try JSONEncoder().encode(request)
        guard !request.queryFragments.isEmpty,
              (urlRequest.httpBody?.count ?? 0) <= 16 * 1024 else {
            throw SourceTraceGatewayError.unprocessable
        }

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: urlRequest)
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            if error.code == .timedOut { throw SourceTraceGatewayError.timeout }
            throw error
        } catch {
            throw error
        }

        guard data.count <= maxResponseBytes else {
            throw SourceTraceGatewayError.oversizedResponse
        }
        guard let http = response as? HTTPURLResponse else {
            throw SourceTraceGatewayError.decodingFailed
        }
        switch http.statusCode {
        case 200...299:
            break
        case 401:
            throw SourceTraceGatewayError.unauthorized
        case 422:
            throw SourceTraceGatewayError.unprocessable
        case 429:
            throw SourceTraceGatewayError.rateLimited
        case 503:
            throw SourceTraceGatewayError.providerUnavailable
        case 504:
            throw SourceTraceGatewayError.timeout
        default:
            throw SourceTraceGatewayError.httpStatus(http.statusCode)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            if let value = try? container.decode(String.self) {
                let fractional = ISO8601DateFormatter()
                fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                if let date = fractional.date(from: value) { return date }
                let standard = ISO8601DateFormatter()
                standard.formatOptions = [.withInternetDateTime]
                if let date = standard.date(from: value) { return date }
            }
            if let interval = try? container.decode(Double.self) {
                return Date(timeIntervalSinceReferenceDate: interval)
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid ISO-8601 date"
            )
        }
        guard let artifact = try? decoder.decode(SourceTraceArtifactV2.self, from: data) else {
            throw SourceTraceGatewayError.decodingFailed
        }
        guard artifact.schemaVersion == 2 else {
            throw SourceTraceGatewayError.unknownSchema(artifact.schemaVersion)
        }
        do {
            try artifact.validatedForPersistence()
        } catch let error as SourceTraceValidationError {
            throw SourceTraceGatewayError.invalidArtifact(error)
        }
        return artifact
    }
}
