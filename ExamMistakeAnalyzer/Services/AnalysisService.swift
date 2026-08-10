import Foundation

/// 分析请求模式。
enum AnalysisRequestMode: String, Codable {
    case core
    case details
    case repair
}

/// 一次 AI 请求的可审计元数据（不包含题干、密钥或原始响应正文）。
struct AnalysisRequestMetadata: Equatable {
    var finishReason: String
    var promptTokens: Int
    var completionTokens: Int
    var requestID: String
    var latencyMilliseconds: Int
}

/// 分析响应：内容 + 元数据。
struct DeepSeekAnalysisResponse: Equatable {
    var content: String
    var metadata: AnalysisRequestMetadata

    var finishReason: String { metadata.finishReason }
}

/// 修复上下文：无效 JSON + 校验错误码（仅请求局部内存，不持久化、不记录日志）。
struct AnalysisV2RepairContext: Equatable {
    var invalidJSON: String
    var validationErrors: [AnalysisValidationError]
}

/// 分析编排结果。`degraded` 只携带错误码与元数据，绝不携带模型文本。
enum AnalysisOutcome: Equatable {
    case valid(AIAnalysisV2, AnalysisRequestMetadata)
    case degraded(errors: [AnalysisValidationError], metadata: AnalysisRequestMetadata)
    case cancelled
}

/// 可注入的分析客户端（生产实现为 DeepSeekService）。
protocol AnalysisV2Client {
    func requestAnalysisV2(input: AnalysisInput, mode: AnalysisRequestMode) async throws -> DeepSeekAnalysisResponse
    func requestDetails(input: AnalysisInput, core: AIAnalysisV2) async throws -> DeepSeekAnalysisResponse
    func repairAnalysisV2(
        input: AnalysisInput,
        invalid: String,
        validationErrors: [AnalysisValidationError]
    ) async throws -> DeepSeekAnalysisResponse
}

/// V1 分析服务（功能开关关闭时使用）。
final class LegacyAnalysisService: QuestionAnalysisProviding {
    @MainActor
    func analyze(record: QuestionRecord, settings: AppSettings) async throws -> (AIAnalysisResult, String) {
        try await settings.makeDeepSeekService().analyzeQuestion(record: record)
    }
}

/// 分析服务的统一抽象（组合根按开关选择实现）。
protocol QuestionAnalysisProviding {}

extension AnalysisService: QuestionAnalysisProviding {}

/// 一次修复编排：核心分析失败（截断/解码/校验失败）时只允许一次 repair，
/// 取消不落库，传输错误向上传播以保护旧的有效结果。
final class AnalysisService {
    private let client: AnalysisV2Client

    init(client: AnalysisV2Client) {
        self.client = client
    }

    func analyze(input: AnalysisInput) async throws -> AnalysisOutcome {
        let first = try await client.requestAnalysisV2(input: input, mode: .core)
        if Task.isCancelled { return .cancelled }

        if first.finishReason != "length",
           let decoded = Self.decode(first.content),
           case .valid(let normalized) = AnalysisValidator.validateAndNormalize(decoded, input: input) {
            return .valid(normalized, first.metadata)
        }

        let errors = Self.validationErrors(in: first.content, input: input)
        let repaired = try await client.repairAnalysisV2(
            input: input,
            invalid: first.content,
            validationErrors: errors
        )
        guard let decoded = Self.decode(repaired.content) else {
            return .degraded(errors: [.invalidJSON], metadata: repaired.metadata)
        }
        switch AnalysisValidator.validateAndNormalize(decoded, input: input) {
        case .valid(let normalized):
            return .valid(normalized, repaired.metadata)
        case .invalid(let validationErrors):
            return .degraded(errors: validationErrors, metadata: repaired.metadata)
        }
    }

    /// 详情加载：基于已校验核心请求补充字段，并把新旧内容合并返回。
    func loadDetails(input: AnalysisInput, core: AIAnalysisV2) async throws -> AnalysisOutcome {
        let response = try await client.requestDetails(input: input, core: core)
        if Task.isCancelled { return .cancelled }
        guard let decoded = Self.decode(response.content) else {
            return .degraded(errors: [.invalidJSON], metadata: response.metadata)
        }
        switch AnalysisValidator.validateAndNormalize(decoded, input: input) {
        case .valid(let normalized):
            let merged = Self.merge(core: core, details: normalized)
            switch AnalysisValidator.validateAndNormalize(merged, input: input) {
            case .valid(let final):
                return .valid(final, response.metadata)
            case .invalid(let errors):
                return .degraded(errors: errors, metadata: response.metadata)
            }
        case .invalid(let errors):
            return .degraded(errors: errors, metadata: response.metadata)
        }
    }

    static func decode(_ content: String) -> AIAnalysisV2? {
        DeepSeekService.decodeAnalysisV2(from: content)
    }

    private static func validationErrors(in content: String, input: AnalysisInput) -> [AnalysisValidationError] {
        guard let decoded = decode(content) else { return [.invalidJSON] }
        return AnalysisValidator.validate(decoded, input: input).errors
    }

    private static func merge(core: AIAnalysisV2, details: AIAnalysisV2) -> AIAnalysisV2 {
        var result = core
        if !details.solution.key.whitespaceTrimmed.isEmpty || !details.solution.steps.isEmpty {
            result.solution = details.solution
        }
        if !details.optionNotes.isEmpty {
            result.optionNotes = details.optionNotes
        }
        if !details.knowledgeTags.isEmpty {
            result.knowledgeTags = details.knowledgeTags
        }
        if !details.trap.whitespaceTrimmed.isEmpty {
            result.trap = details.trap
        }
        if !details.actions.isEmpty {
            result.actions = details.actions
        }
        return result
    }
}
