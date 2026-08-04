import XCTest
@testable import ExamMistakeAnalyzer

final class StructuredReportTests: XCTestCase {

    override func tearDown() {
        URLProtocolStub.handler = nil
        super.tearDown()
    }

    func testPeriodicReportRoundTripsAndNormalizesBullets() throws {
        let report = PeriodicReportV2(
            periodLabel: "最近一月",
            sections: [
                .init(id: "overall", title: "总体评估", bullets: ["a", "b", "c", "d"]),
                .init(id: "empty", title: "", bullets: [])
            ]
        )
        let data = try JSONEncoder().encode(report)
        let decoded = try JSONDecoder().decode(PeriodicReportV2.self, from: data)
        XCTAssertEqual(decoded, report)

        let normalized = report.normalized
        XCTAssertEqual(normalized.sections.count, 1)
        XCTAssertEqual(normalized.sections.first?.bullets.count, 3)
    }

    func testPracticeQuestionRoundTripsAndCorrectAnswerIsAnOption() throws {
        let question = PracticeQuestionV2(
            id: "q1",
            stem: "（合成题）题干",
            options: ["A. 甲", "B. 乙"],
            correctAnswer: "B",
            userResponse: nil,
            explanation: "解析",
            targetErrorCode: "关键词忽略"
        )
        let data = try JSONEncoder().encode(question)
        let decoded = try JSONDecoder().decode(PracticeQuestionV2.self, from: data)
        XCTAssertEqual(decoded, question)
        XCTAssertTrue(question.options.map { String($0.prefix(1)) }.contains(question.correctAnswer))
    }

    func testPeriodicReportPromptRequiresStableSectionIDs() {
        XCTAssertTrue(PromptBuilder.periodicReportV2System().contains("sections"))
        XCTAssertTrue(PromptBuilder.periodicReportV2System().contains("bullets"))
    }

    func testPracticePromptRequiresCorrectAnswerInOptions() {
        XCTAssertTrue(PromptBuilder.practiceQuestionsV2System().contains("correctAnswer"))
    }

    func testGeneratePeriodicReportV2DecodesAndCapsBullets() async throws {
        let report = PeriodicReportV2(
            periodLabel: "最近一月",
            sections: [.init(id: "overall", title: "总体评估", bullets: ["1", "2", "3", "4"])]
        )
        let content = String(decoding: try JSONEncoder().encode(report), as: UTF8.self)
        let responseData = try JSONSerialization.data(withJSONObject: [
            "id": "req-report",
            "choices": [["message": ["content": content], "finish_reason": "stop"]],
            "usage": ["prompt_tokens": 1, "completion_tokens": 2]
        ])
        URLProtocolStub.handler = { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, responseData)
        }
        let service = DeepSeekService(apiKey: "test-key", session: makeStubSession())
        let decoded = try await service.generatePeriodicReportV2(summary: "synthetic")
        XCTAssertEqual(decoded.sections.first?.id, "overall")
        XCTAssertEqual(decoded.sections.first?.bullets.count, 3)
    }

    func testGeneratePracticeQuestionsV2RejectsInvalidAnswers() async throws {
        let valid = PracticeQuestionV2(
            id: "q1",
            stem: "（合成题）题干一",
            options: ["A. 甲", "B. 乙", "C. 丙", "D. 丁"],
            correctAnswer: "B",
            userResponse: nil,
            explanation: "解析",
            targetErrorCode: "关键词忽略"
        )
        let invalid = PracticeQuestionV2(
            id: "q2",
            stem: "（合成题）题干二",
            options: ["A. 甲", "B. 乙"],
            correctAnswer: "F",
            userResponse: nil,
            explanation: "解析",
            targetErrorCode: "其他"
        )
        let content = String(
            decoding: try JSONEncoder().encode(PracticeQuestionSetV2(questions: [valid, invalid])),
            as: UTF8.self
        )
        let responseData = try JSONSerialization.data(withJSONObject: [
            "choices": [["message": ["content": content]]]
        ])
        URLProtocolStub.handler = { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, responseData)
        }
        let service = DeepSeekService(apiKey: "test-key", session: makeStubSession())
        let questions = try await service.generatePracticeQuestionsV2(weaknessSummary: "synthetic")
        XCTAssertEqual(questions.count, 1)
        XCTAssertEqual(questions.first?.id, "q1")
    }

    private func makeStubSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [URLProtocolStub.self]
        return URLSession(configuration: config)
    }
}
