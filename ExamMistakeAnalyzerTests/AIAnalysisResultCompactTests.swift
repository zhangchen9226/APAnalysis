import XCTest
@testable import ExamMistakeAnalyzer

final class AIAnalysisResultCompactTests: XCTestCase {

    func testCompactClipsLongFields() {
        let long = String(repeating: "漏看转折导致误选干扰项。", count: 20)
        let result = AIAnalysisResult(
            errorType: "关键词忽略关键词忽略关键词忽略",
            thinkingBug: long,
            knowledgePoint: long,
            whyCorrectAnswerIsRight: long,
            whyUserAnswerIsWrong: long,
            improvementSuggestion: long,
            similarTrap: long,
            nextPracticeAdvice: long,
            solutionWalkthrough: long,
            optionAnalysis: long,
            examTip: long
        ).compacted()

        XCTAssertLessThanOrEqual(Array(result.errorType).count, 20)
        XCTAssertLessThanOrEqual(Array(result.thinkingBug).count, 50)
        XCTAssertLessThanOrEqual(Array(result.whyUserAnswerIsWrong).count, 105)
        XCTAssertLessThanOrEqual(Array(result.solutionWalkthrough).count, 285)
        XCTAssertFalse(result.thinkingBug.isEmpty)
    }

    func testCompactDropsNearDuplicateTrapAndMergesPracticeAdvice() {
        let wrong = "只看了转折前的背景句，没抓住转折后结论。"
        let result = AIAnalysisResult(
            thinkingBug: "只看了转折前的背景句，没抓住转折后结论。",
            whyUserAnswerIsWrong: wrong,
            improvementSuggestion: "遇到转折先圈结论句再选。",
            similarTrap: "只看了转折前的背景句，没抓住转折后结论。",
            nextPracticeAdvice: "遇到转折先圈结论句再选。",
            examTip: "无"
        ).compacted()

        XCTAssertTrue(result.similarTrap.isEmpty, "与错因重复的陷阱应清空")
        XCTAssertTrue(result.nextPracticeAdvice.isEmpty, "与改进建议重复的训练建议应清空")
        XCTAssertTrue(result.examTip.isEmpty)
        XCTAssertFalse(result.whyUserAnswerIsWrong.isEmpty)
    }
}
