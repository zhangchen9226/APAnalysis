import XCTest
@testable import ExamMistakeAnalyzer

final class DeepSeekSourceAssessmentTests: XCTestCase {
    private var session: URLSession!

    override func setUp() {
        super.setUp()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [URLProtocolStub.self]
        session = URLSession(configuration: configuration)
    }

    override func tearDown() {
        URLProtocolStub.handler = nil
        session.invalidateAndCancel()
        super.tearDown()
    }

    func testVisionResultDecodesSubtypeWhileLegacyJSONRemainsCompatible() throws {
        let current = try JSONDecoder().decode(
            VisionOCRResult.self,
            from: Data(#"{"stem":"题干","questionSubtype":"cloze","rawText":"原文"}"#.utf8)
        )
        let legacy = try JSONDecoder().decode(
            VisionOCRResult.self,
            from: Data(#"{"stem":"题干","rawText":"原文"}"#.utf8)
        )

        XCTAssertEqual(current.questionSubtype, .cloze)
        XCTAssertNil(legacy.questionSubtype)
    }

    func testAssessmentSendsAtMostFiveCandidatesAndDecodesResponse() async throws {
        let candidates = (0..<7).map {
            SourceCandidate(
                title: "标题\($0)",
                url: "https://example.com/\($0)",
                siteName: "站点",
                snippet: "正文\($0)",
                publishedAtText: "2024-01-0\($0 + 1)"
            )
        }
        URLProtocolStub.handler = { request in
            let body = try XCTUnwrap(request.bodyData)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
            let messages = try XCTUnwrap(json["messages"] as? [[String: Any]])
            let messageText = messages.compactMap { $0["content"] as? String }.joined()
            XCTAssertTrue(messageText.contains("https://example.com/4"))
            XCTAssertFalse(messageText.contains("https://example.com/5"))
            XCTAssertTrue(messageText.contains("只允许从候选 URL"))

            let content = #"{"confirmed":true,"selectedURL":"https://example.com/0","confidence":0.93,"evidence":"标题、日期和连续正文均吻合","rejectionSummary":"其他页面较晚","hasSourceChainGap":false}"#
            return (
                HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                try Self.chatResponse(content: content)
            )
        }

        let result = try await DeepSeekService(apiKey: "key", session: session)
            .assessSource(stem: "一段完整题干", candidates: candidates)

        XCTAssertTrue(result.confirmed)
        XCTAssertEqual(result.selectedURL, "https://example.com/0")
        XCTAssertEqual(result.confidence, 0.93, accuracy: 0.001)
    }

    func testAssessmentRejectsInventedCandidateURL() async throws {
        URLProtocolStub.handler = { request in
            let content = #"{"confirmed":true,"selectedURL":"https://invented.example/article","confidence":0.99,"evidence":"看似匹配","rejectionSummary":"","hasSourceChainGap":false}"#
            return (
                HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                try Self.chatResponse(content: content)
            )
        }
        let candidates = [
            SourceCandidate(title: "候选", url: "https://example.com/real", siteName: "站点", snippet: "正文", publishedAtText: "")
        ]

        let result = try await DeepSeekService(apiKey: "key", session: session)
            .assessSource(stem: "题干", candidates: candidates)

        XCTAssertFalse(result.confirmed)
        XCTAssertTrue(result.hasSourceChainGap)
    }

    private static func chatResponse(content: String) throws -> Data {
        try JSONSerialization.data(withJSONObject: [
            "choices": [["message": ["content": content]]]
        ])
    }
}
