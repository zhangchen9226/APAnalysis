import XCTest
@testable import ExamMistakeAnalyzer

final class DeepSeekWeaknessPracticeTests: XCTestCase {

    override func tearDown() {
        URLProtocolStub.handler = nil
        super.tearDown()
    }

    func testGeneratePracticeQuestionsCapsAtFiveAndRejectsInvalidAnswers() async throws {
        let valid = PracticeQuestionV2(
            id: "q1",
            stem: "（合成题）题干一",
            options: ["A. 甲", "B. 乙", "C. 丙", "D. 丁"],
            correctAnswer: "B",
            userResponse: nil,
            explanation: "解析：关键词忽略",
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
        let extra = (0..<5).map { index in
            PracticeQuestionV2(
                id: "extra-\(index)",
                stem: "（合成题）额外 \(index)",
                options: ["A. 甲", "B. 乙", "C. 丙", "D. 丁"],
                correctAnswer: "C",
                userResponse: nil,
                explanation: "解析",
                targetErrorCode: "关键词忽略"
            )
        }
        let content = String(
            decoding: try JSONEncoder().encode(
                PracticeQuestionSetV2(questions: [valid, invalid] + extra)
            ),
            as: UTF8.self
        )
        let responseData = try JSONSerialization.data(withJSONObject: [
            "choices": [["message": ["content": content]]]
        ])
        URLProtocolStub.handler = { request in
            (HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!, responseData)
        }

        let session = makeStubSession()
        let questions = try await DeepSeekService(apiKey: "test-key", session: session)
            .generatePracticeQuestionsV2(weaknessSummary: "synthetic")
        XCTAssertLessThanOrEqual(questions.count, 5)
        XCTAssertFalse(questions.contains { $0.id == "q2" })
        XCTAssertTrue(questions.allSatisfy { $0.explanation.contains("解析") })
    }

    private func makeStubSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [URLProtocolStub.self]
        return URLSession(configuration: config)
    }
}
