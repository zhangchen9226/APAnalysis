import XCTest
@testable import ExamMistakeAnalyzer

final class DeepSeekShenlunAnalysisTests: XCTestCase {

    override func tearDown() {
        URLProtocolStub.handler = nil
        super.tearDown()
    }

    func testRequestContainsTailAndSingleURL() async throws {
        var paragraphs = (0..<30).map { "第\($0)段：推进基层治理需要精准回应群众需求。" }
        paragraphs.append("TAIL_MARKER_AFTER_900")
        let article = OpinionArticle.fixture(paragraphs: paragraphs)

        var capturedUserPrompt = ""
        URLProtocolStub.handler = { request in
            let body = try XCTUnwrap(request.bodyData)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
            let messages = json["messages"] as? [[String: String]] ?? []
            capturedUserPrompt = messages.first { $0["role"] == "user" }?["content"] ?? ""
            let system = messages.first { $0["role"] == "system" }?["content"] ?? ""
            XCTAssertTrue(system.contains("thesis"))
            XCTAssertTrue(system.contains("themes"))
            XCTAssertTrue(system.contains("category"))
            XCTAssertTrue(system.contains("paragraphIndex"))
            XCTAssertTrue(system.contains("sourceExcerpt"))

            let payload = ShenlunArticleAnalysisPayload(
                articleURL: article.url,
                thesis: "基层治理重在精准",
                themes: [],
                items: []
            )
            let data = try JSONEncoder().encode(payload)
            return (HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!, data)
        }

        let service = DeepSeekService(
            apiKey: "test-key",
            session: makeStubSession()
        )
        let context = ShenlunContextSelector.context(for: article)
        let payload = try await service.generateShenlunAnalysis(article: article, context: context)

        XCTAssertEqual(payload.articleURL, article.url)
        XCTAssertTrue(capturedUserPrompt.contains("TAIL_MARKER_AFTER_900"))
        XCTAssertEqual(
            capturedUserPrompt.components(separatedBy: article.url).count - 1,
            1
        )
    }

    private func makeStubSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [URLProtocolStub.self]
        return URLSession(configuration: config)
    }
}
