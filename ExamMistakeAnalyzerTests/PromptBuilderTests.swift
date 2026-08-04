import XCTest
@testable import ExamMistakeAnalyzer

final class PromptBuilderTests: XCTestCase {

    func testPromptOnlyContainsCurrentQuestionTypeMethod() {
        let prompt = PromptBuilder.analysisV2(input: .fixture(type: .ziliao), mode: .core)
        XCTAssertTrue(prompt.contains("ABRX"))
        XCTAssertFalse(prompt.contains("图形推理"))
        XCTAssertFalse(prompt.contains("逻辑填空语境"))
    }

    func testMissingReasonPromptForbidsInventedThinking() {
        let prompt = PromptBuilder.analysisV2(input: .fixture(userReason: ""), mode: .core)
        XCTAssertTrue(prompt.contains("missingInputs"))
        XCTAssertTrue(prompt.contains("不得推测用户未提供的思考过程"))
    }

    func testDetailsPromptEmbedsValidatedCore() {
        let prompt = PromptBuilder.analysisV2(
            input: .fixture(type: .yuyan),
            mode: .details,
            core: .serviceFixture()
        )
        XCTAssertTrue(prompt.contains("已校验的核心分析"))
        XCTAssertTrue(prompt.contains("未抓住转折后的结论句"))
    }

    func testRepairPromptContainsInvalidJSONAndErrorCodes() {
        let prompt = PromptBuilder.analysisV2(
            input: .fixture(type: .yuyan),
            mode: .repair,
            repairContext: .init(
                invalidJSON: "{}",
                validationErrors: [.missingDiagnosis, .headlineTooLong]
            )
        )
        XCTAssertTrue(prompt.contains("上一次无效输出"))
        XCTAssertTrue(prompt.contains("缺少诊断"))
        XCTAssertTrue(prompt.contains("headline 超长"))
    }
}

// MARK: - 测试夹具

extension AnalysisInput {
    static func fixture(type: QuestionType = .qita, userReason: String = "我漏看了转折词") -> AnalysisInput {
        AnalysisInput(
            questionType: type,
            stem: "（合成题）基层工作千头万绪，____，只要坚持群众路线就能找到方法。",
            options: ["精准", "精细", "精确", "精密"],
            correctAnswer: "B",
            userAnswer: "A",
            userReason: userReason
        )
    }
}
