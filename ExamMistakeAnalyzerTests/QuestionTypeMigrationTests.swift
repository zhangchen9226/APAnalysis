import XCTest
@testable import ExamMistakeAnalyzer

final class QuestionTypeMigrationTests: XCTestCase {

    func testPoliticalTheoryIsAFirstClassQuestionType() {
        XCTAssertTrue(QuestionType.allCases.contains(.zhengzhiLilun))
        XCTAssertFalse(QuestionType.zhengzhiLilun.systemImage.isEmpty)
    }

    func testPromptBuilderHasPoliticalTheoryStrategy() {
        let prompt = PromptBuilder.analysisV2(
            input: .politicalFixture(type: .zhengzhiLilun),
            mode: .core
        )
        XCTAssertTrue(prompt.contains("政治理论"))
    }
}

extension AnalysisInput {
    static func politicalFixture(type: QuestionType) -> AnalysisInput {
        AnalysisInput(
            questionType: type,
            stem: "（合成题）政治理论题干",
            options: ["A", "B", "C", "D"],
            correctAnswer: "B",
            userAnswer: "A",
            userReason: "合成理由"
        )
    }
}
