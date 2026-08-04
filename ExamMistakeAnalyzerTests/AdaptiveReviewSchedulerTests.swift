import XCTest
@testable import ExamMistakeAnalyzer

final class AdaptiveReviewSchedulerTests: XCTestCase {

    func testMasteredIntervalsAdvanceThreeSevenFifteenThirtySixtyDays() {
        let intervals = (0..<5).map { stage in
            AdaptiveReviewScheduler.transition(
                stage: stage,
                lapses: 0,
                outcome: .mastered,
                now: .fixture
            ).intervalDays
        }
        XCTAssertEqual(intervals, [3, 7, 15, 30, 60])
    }

    func testStillConfusedResetsStageAndSchedulesOneDay() {
        let transition = AdaptiveReviewScheduler.transition(
            stage: 2,
            lapses: 1,
            outcome: .stillConfused,
            now: .fixture
        )
        XCTAssertEqual(transition.newStage, 0)
        XCTAssertEqual(transition.newLapseCount, 2)
        XCTAssertEqual(transition.intervalDays, 1)
        XCTAssertEqual(
            transition.nextReviewAt,
            Calendar.beijingFixture.date(byAdding: .day, value: 1, to: .fixture)!
        )
    }

    func testPartialKeepsStageAndSchedulesThreeDays() {
        let transition = AdaptiveReviewScheduler.transition(
            stage: 1,
            lapses: 0,
            outcome: .partial,
            now: .fixture
        )
        XCTAssertEqual(transition.newStage, 1)
        XCTAssertEqual(transition.intervalDays, 3)
    }
}
