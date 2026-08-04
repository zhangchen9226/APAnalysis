import XCTest
@testable import ExamMistakeAnalyzer

final class AnalysisValidatorTests: XCTestCase {

    func testValidatorRejectsOverlongAndInventedOption() {
        var value = AIAnalysisV2.fixture(headline: String(repeating: "长", count: 37))
        value.optionNotes = [.init(option: "F", verdict: .wrong, reason: "输入不存在")]
        let result = AnalysisValidator.validate(value, input: .fixture(options: ["A", "B", "C", "D"]))
        XCTAssertTrue(result.errors.contains(.headlineTooLong))
        XCTAssertTrue(result.errors.contains(.unknownOption("F")))
    }

    func testValidatorAcceptsValidCore() {
        let result = AnalysisValidator.validate(
            .fixture(headline: "未抓住转折后的结论句"),
            input: .fixture(options: ["A", "B", "C", "D"])
        )
        XCTAssertTrue(result.errors.isEmpty)
    }

    func testValidatorRequiresMissingInputDeclaration() {
        let result = AnalysisValidator.validate(
            .fixture(headline: "无理由诊断"),
            input: .fixture(options: ["A", "B", "C", "D"], userReason: "")
        )
        XCTAssertTrue(result.errors.contains(.missingInputNotDeclared(.userReason)))
    }
}

// MARK: - 测试夹具

extension AIAnalysisV2 {
    static func fixture(headline: String) -> AIAnalysisV2 {
        AIAnalysisV2(
            diagnosis: AnalysisDiagnosis(
                errorCode: .keywordIgnored,
                thinkingCode: .evidenceSkipped,
                headline: headline,
                evidence: ["题干用“但”转向后半段"],
                confidence: 0.8,
                missingInputs: []
            ),
            contrast: AnswerContrast(
                userChoice: "A",
                correctChoice: "B",
                decisiveDifference: "题干用“但”转向后半段"
            ),
            solution: AnalysisSolution(key: "先圈转折词，再读结论句", steps: []),
            actions: [],
            knowledgeTags: ["转折关系"],
            trap: "转折后的内容才是作者观点",
            optionNotes: []
        )
    }
}

extension AnalysisInput {
    static func fixture(options: [String], userReason: String = "我漏看了转折词") -> AnalysisInput {
        AnalysisInput(
            questionType: .yuyan,
            stem: "（合成题）基层工作千头万绪，____，只要坚持群众路线就能找到方法。",
            options: options,
            correctAnswer: "B",
            userAnswer: "A",
            userReason: userReason
        )
    }
}
