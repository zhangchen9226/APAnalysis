import XCTest
@testable import ExamMistakeAnalyzer

final class AbilityProfileCalculatorTests: XCTestCase {

    func testMistakesAloneCannotProducePaperAccuracy() {
        let profile = AbilityProfileCalculator().compute(
            questions: .mistakesOnly,
            events: [],
            papers: []
        )
        XCTAssertNil(profile.paperAccuracy)
        XCTAssertNotNil(profile.mistakeMasteryRate)
    }

    func testEveryMetricExposesSampleSizeAndSource() {
        let profile = AbilityProfileCalculator().compute(
            questions: .fixture,
            events: .fixture,
            papers: .fixture
        )
        XCTAssertTrue(
            profile.metrics.allSatisfy { $0.sampleSize > 0 && !$0.sourceDescription.isEmpty }
        )
    }

    func testNoEventsHidesRetentionMetric() {
        let profile = AbilityProfileCalculator().compute(
            questions: .fixture,
            events: [],
            papers: .fixture
        )
        XCTAssertNil(profile.reviewRetention)
    }

    func testProfileNeverUsesOpaqueOverallScore() {
        let profile = AbilityProfileCalculator().compute(
            questions: .fixture,
            events: .fixture,
            papers: .fixture
        )
        XCTAssertFalse(profile.metrics.contains { $0.id == "overallScore" })
    }
}

// MARK: - 测试夹具

extension Array where Element == QuestionRecord {
    static var mistakesOnly: [QuestionRecord] {
        (0..<6).map { index in
            QuestionRecord.fixture(
                errorCode: .keywordIgnored,
                headline: "错题 \(index)"
            )
        }
    }

    static var fixture: [QuestionRecord] {
        var records = mistakesOnly
        records[0].masteryEnum = .mastered
        records[1].masteryEnum = .mastered
        return records
    }
}

extension Array where Element == StudyEventRecord {
    static var fixture: [StudyEventRecord] {
        [
            StudyEventRecord(
                kind: .review,
                occurredAt: .fixture,
                module: "言语理解",
                sourceID: "q-1",
                attemptedCount: 4,
                correctCount: 3,
                outcome: "mastered"
            ),
            StudyEventRecord(
                kind: .practice,
                occurredAt: .fixture,
                module: "资料分析",
                sourceID: "q-2",
                attemptedCount: 2,
                correctCount: 1,
                outcome: "partial"
            ),
        ]
    }
}

extension Array where Element == ExamPaperReview {
    static var fixture: [ExamPaperReview] {
        [
            ExamPaperReview(
                paperName: "模拟卷",
                examType: "行测",
                dateTaken: .fixture,
                totalTimeMinutes: 75,
                moduleEntries: [
                    .init(module: .yuyan, questionCount: 40, correctCount: 30, timeMinutes: 40),
                    .init(module: .panduan, questionCount: 40, correctCount: 32, timeMinutes: 35),
                ],
                createdAt: .fixture
            ),
        ]
    }
}
