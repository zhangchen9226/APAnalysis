import XCTest
@testable import ExamMistakeAnalyzer

@MainActor
final class StatisticsV2Tests: XCTestCase {

    func testStatisticsGroupsDifferentWordingByStableCode() {
        let records = [
            QuestionRecord.fixture(errorCode: .keywordIgnored, headline: "漏看但"),
            QuestionRecord.fixture(errorCode: .keywordIgnored, headline: "忽略然而")
        ]
        let data = StatisticsViewModel().compute(from: records)
        XCTAssertEqual(data.topErrorTypes.first?.name, ErrorCategory.keywordIgnored.rawValue)
        XCTAssertEqual(data.topErrorTypes.first?.count, 2)
    }

    func testLegacyRecordsNormalizeToStableCodes() {
        let records = [
            QuestionRecord(errorType: "漏看了转折（关键词忽略）", thinkingBug: "evidenceSkipped"),
            QuestionRecord(errorType: "关键词忽略", thinkingBug: "")
        ]
        let data = StatisticsViewModel().compute(from: records)
        XCTAssertEqual(data.topErrorTypes.first?.name, ErrorCategory.keywordIgnored.rawValue)
        XCTAssertEqual(data.topErrorTypes.first?.count, 2)
        XCTAssertTrue(data.topThinkingBugs.contains {
            $0.name == ThinkingErrorCode.evidenceSkipped.rawValue && $0.count == 1
        })
        XCTAssertTrue(data.topThinkingBugs.contains { $0.name == ThinkingErrorCode.unknown.rawValue })
    }

    func testErrorAggregatesIncludeRepeatedCountLastOccurrenceAndRecurrence() {
        let now = Date.fixture
        let calendar = Calendar.beijingFixture
        let fortyDaysAgo = calendar.date(byAdding: .day, value: -40, to: now)!
        let fiveDaysAgo = calendar.date(byAdding: .day, value: -5, to: now)!
        let records = [
            QuestionRecord.fixture(errorCode: .keywordIgnored, headline: "旧", createdAt: fortyDaysAgo),
            QuestionRecord.fixture(errorCode: .keywordIgnored, headline: "新", createdAt: fiveDaysAgo)
        ]
        let data = StatisticsViewModel().compute(from: records, now: now)
        let aggregate = data.errorAggregates.first
        XCTAssertEqual(aggregate?.category, .keywordIgnored)
        XCTAssertEqual(aggregate?.count, 2)
        XCTAssertEqual(aggregate?.lastOccurrence, fiveDaysAgo)
        XCTAssertEqual(aggregate?.recurrenceRate30Days ?? -1, 0.5, accuracy: 0.001)
    }
}

// MARK: - 测试夹具

extension QuestionRecord {
    static func fixture(
        errorCode: ErrorCategory,
        headline: String,
        createdAt: Date = .fixture
    ) -> QuestionRecord {
        let record = QuestionRecord()
        record.applyAnalysisV2(
            AIAnalysisV2(
                diagnosis: AnalysisDiagnosis(
                    errorCode: errorCode,
                    thinkingCode: .evidenceSkipped,
                    headline: headline,
                    evidence: [],
                    confidence: 0.8,
                    missingInputs: []
                ),
                contrast: AnswerContrast(userChoice: "A", correctChoice: "B", decisiveDifference: "差异"),
                solution: AnalysisSolution(key: "思路", steps: []),
                actions: [],
                knowledgeTags: ["资料分析"],
                trap: "",
                optionNotes: []
            ),
            metadata: .fixture
        )
        record.createdAt = createdAt
        return record
    }
}
