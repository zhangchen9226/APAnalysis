import Foundation

enum BaiduWebSearchError: LocalizedError {
    case missingAPIKey
    case invalidURL
    case httpError(Int)
    case businessError(code: String, requestID: String?)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "尚未配置百度搜索 API Key，请前往设置页填写。"
        case .invalidURL:
            return "百度搜索 API 地址无效。"
        case .httpError(let statusCode):
            return "百度搜索请求失败（HTTP \(statusCode)）。"
        case .businessError(let code, _):
            return "百度搜索请求失败（业务错误 code=\(code)）。"
        case .invalidResponse:
            return "百度搜索返回格式无法解析。"
        }
    }
}

final class BaiduWebSearchService {
    private let apiKey: String
    private let endpoint: URL
    private let session: URLSession

    init(
        apiKey: String,
        endpoint: URL = URL(string: "https://qianfan.baidubce.com/v2/ai_search/web_search")!,
        session: URLSession = .shared
    ) {
        self.apiKey = apiKey
        self.endpoint = endpoint
        self.session = session
    }

    func search(query: String) async throws -> [SourceCandidate] {
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw BaiduWebSearchError.missingAPIKey
        }

        let body = SearchRequest(
            messages: [.init(role: "user", content: query)],
            searchSource: "baidu_search_v2",
            resourceTypeFilter: [.init(type: "web", topK: 20)]
        )
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw BaiduWebSearchError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw BaiduWebSearchError.httpError(http.statusCode)
        }
        // 2xx 业务错误与解码失败区分开
        if let errorBody = try? JSONDecoder().decode(SearchErrorResponse.self, from: data),
           !errorBody.code.isEmpty {
            throw BaiduWebSearchError.businessError(
                code: errorBody.code,
                requestID: errorBody.requestID
            )
        }
        guard let decoded = try? JSONDecoder().decode(SearchResponse.self, from: data) else {
            throw BaiduWebSearchError.invalidResponse
        }

        return decoded.references.compactMap { reference in
            guard reference.type == nil || reference.type == "web",
                  !reference.title.isEmpty,
                  !reference.url.isEmpty else {
                return nil
            }
            return SourceCandidate(
                title: reference.title,
                url: reference.url,
                siteName: reference.website.nonempty ?? reference.webAnchor.nonempty ?? "",
                snippet: reference.snippet.nonempty ?? reference.content.nonempty ?? "",
                publishedAtText: reference.date
            )
        }
    }
}

private extension BaiduWebSearchService {
    struct SearchRequest: Encodable {
        let messages: [Message]
        let searchSource: String
        let resourceTypeFilter: [ResourceType]

        enum CodingKeys: String, CodingKey {
            case messages
            case searchSource = "search_source"
            case resourceTypeFilter = "resource_type_filter"
        }

        struct Message: Encodable {
            let role: String
            let content: String
        }

        struct ResourceType: Encodable {
            let type: String
            let topK: Int

            enum CodingKeys: String, CodingKey {
                case type
                case topK = "top_k"
            }
        }
    }

    struct SearchResponse: Decodable {
        let references: [Reference]

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            references = try container.decodeIfPresent([Reference].self, forKey: .references) ?? []
        }

        enum CodingKeys: String, CodingKey { case references }

        struct Reference: Decodable {
            let title: String
            let url: String
            let website: String
            let webAnchor: String
            let snippet: String
            let content: String
            let date: String
            let type: String?

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
                url = try container.decodeIfPresent(String.self, forKey: .url) ?? ""
                website = try container.decodeIfPresent(String.self, forKey: .website) ?? ""
                webAnchor = try container.decodeIfPresent(String.self, forKey: .webAnchor) ?? ""
                snippet = try container.decodeIfPresent(String.self, forKey: .snippet) ?? ""
                content = try container.decodeIfPresent(String.self, forKey: .content) ?? ""
                date = try container.decodeIfPresent(String.self, forKey: .date) ?? ""
                type = try container.decodeIfPresent(String.self, forKey: .type)
            }

            enum CodingKeys: String, CodingKey {
                case title, url, website, snippet, content, date, type
                case webAnchor = "web_anchor"
            }
        }
    }

    struct SearchErrorResponse: Decodable {
        let code: String
        let message: String
        let requestID: String?

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            code = (try? container.decodeIfPresent(String.self, forKey: .code)) ?? ""
            message = (try? container.decodeIfPresent(String.self, forKey: .message)) ?? ""
            requestID = try? container.decodeIfPresent(String.self, forKey: .requestID)
        }

        enum CodingKeys: String, CodingKey {
            case code, message
            case requestID = "request_id"
        }
    }
}

private extension String {
    var nonempty: String? { isEmpty ? nil : self }
}
