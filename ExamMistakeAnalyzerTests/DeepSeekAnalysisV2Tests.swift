import XCTest
@testable import ExamMistakeAnalyzer

final class DeepSeekAnalysisV2Tests: XCTestCase {

    override func tearDown() {
        URLProtocolStub.handler = nil
        super.tearDown()
    }

    func testOrdinaryAnalysisRequestHasTokenLimitAndJSONFormat() throws {
        let request = try DeepSeekService.makeAnalysisV2Request(input: .apiFixture(type: .yuyan), mode: .core)
        XCTAssertEqual(request.maxTokens, 1_000)
        XCTAssertEqual(request.responseFormat.type, "json_object")
    }

    func testQuantityDetailsRequestUsesHigherTokenLimit() throws {
        let request = try DeepSeekService.makeAnalysisV2Request(input: .apiFixture(type: .shuliang), mode: .details)
        XCTAssertEqual(request.maxTokens, 1_400)
    }

    func testRepairRunsAtTemperatureZero() throws {
        let request = try DeepSeekService.makeAnalysisV2Request(input: .apiFixture(type: .yuyan), mode: .repair)
        XCTAssertEqual(request.temperature, 0)
    }

    func testRequestAnalysisV2DecodesFinishReasonAndUsage() async throws {
        let responseJSON = """
        {"id":"req-123","choices":[{"message":{"content":"{}"},"finish_reason":"length"}],"usage":{"prompt_tokens":100,"completion_tokens":200}}
        """
        URLProtocolStub.handler = { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data(responseJSON.utf8))
        }
        let service = DeepSeekService(
            apiKey: "test-key",
            session: makeStubSession()
        )
        let result = try await service.requestAnalysisV2(input: .apiFixture(type: .yuyan), mode: .core)
        XCTAssertEqual(result.finishReason, "length")
        XCTAssertEqual(result.metadata.promptTokens, 100)
        XCTAssertEqual(result.metadata.completionTokens, 200)
        XCTAssertEqual(result.metadata.requestID, "req-123")
    }

    private func makeStubSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [URLProtocolStub.self]
        return URLSession(configuration: config)
    }
}

// MARK: - 测试夹具

extension AnalysisInput {
    static func apiFixture(type: QuestionType = .qita, userReason: String = "我漏看了转折词") -> AnalysisInput {
        AnalysisInput(
            questionType: type,
            stem: "（合成题）基层工作千头万绪，____，只要坚持群众路线就能找到方法。",
            options: ["A", "B", "C", "D"],
            correctAnswer: "B",
            userAnswer: "A",
            userReason: userReason
        )
    }
}
