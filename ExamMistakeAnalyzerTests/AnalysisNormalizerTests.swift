import XCTest
@testable import ExamMistakeAnalyzer

final class AnalysisNormalizerTests: XCTestCase {

    func testNormalizerDropsParaphrasedCrossSectionDuplicate() {
        let normalized = AnalysisNormalizer.normalize(.fixtureWithRepeatedTurnEvidence)
        XCTAssertEqual(normalized.allSentences.filter { $0.contains("转折后") }.count, 1)
    }

    func testNormalizerKeepsSimilarSentencesWithDifferentPercentages() {
        let normalized = AnalysisNormalizer.normalize(.fixtureWithValues("增长10%", "增长12%"))
        XCTAssertTrue(normalized.allSentences.contains("增长10%"))
        XCTAssertTrue(normalized.allSentences.contains("增长12%"))
    }
}

// MARK: - 测试夹具

extension AIAnalysisV2 {
    /// 证据与陷阱字段用不同引号表述同一句“转折后”内容，归一化后应只保留一处。
    static var fixtureWithRepeatedTurnEvidence: AIAnalysisV2 {
        AIAnalysisV2(
            diagnosis: AnalysisDiagnosis(
                errorCode: .keywordIgnored,
                thinkingCode: .evidenceSkipped,
                headline: "漏读了转折词后的重点",
                evidence: ["题干用“但”转折后，重点在后半段"],
                confidence: 0.8,
                missingInputs: []
            ),
            contrast: AnswerContrast(
                userChoice: "A",
                correctChoice: "B",
                decisiveDifference: "关键在于后半段"
            ),
            solution: AnalysisSolution(key: "圈出转折词再作答", steps: []),
            actions: [],
            knowledgeTags: ["转折关系"],
            trap: "题干用「但」转折后，重点在后半段",
            optionNotes: []
        )
    }

    /// 两个句子仅百分比不同，属于不同事实，必须同时保留。
    static func fixtureWithValues(_ first: String, _ second: String) -> AIAnalysisV2 {
        AIAnalysisV2(
            diagnosis: AnalysisDiagnosis(
                errorCode: .calculationError,
                thinkingCode: .calculationPathInefficient,
                headline: "增长数据区分错误",
                evidence: ["2025年较上年\(first)", "2026年较上年\(second)"],
                confidence: 0.9,
                missingInputs: []
            ),
            contrast: AnswerContrast(
                userChoice: "B",
                correctChoice: "C",
                decisiveDifference: "两个年份对应的增速不同"
            ),
            solution: AnalysisSolution(key: "分别读取两个年份的增速", steps: []),
            actions: [],
            knowledgeTags: ["增长率"],
            trap: "注意年份对应的增速不同",
            optionNotes: []
        )
    }
}
