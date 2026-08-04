import XCTest
@testable import ExamMistakeAnalyzer

final class DailyPlanBuilderTests: XCTestCase {

    func testPlanPriorityAndBudgetAreDeterministic() {
        let plan = DailyPlanBuilder(calendar: .beijingFixture).build(
            date: .fixture,
            availableMinutes: 45,
            dueReviews: .ten,
            weakness: .supported(.ziliao),
            political: .available,
            shenlun: .available
        )
        XCTAssertEqual(plan.tasks.first?.kind, .dueReview)
        XCTAssertLessThanOrEqual(plan.tasks.map(\.estimatedMinutes).reduce(0, +), 45)
    }

    func testNoEvidenceDoesNotCreateFakeWeaknessTask() {
        XCTAssertFalse(
            DailyPlanBuilder.fixture.build(
                date: .fixture,
                availableMinutes: 45,
                dueReviews: .ten,
                weakness: .insufficientData,
                political: .available,
                shenlun: .available
            ).tasks.contains { $0.kind == .weaknessDrill }
        )
    }

    func testBudgetTruncatesLowPriorityTasks() {
        let plan = DailyPlanBuilder.fixture.build(
            date: .fixture,
            availableMinutes: 30,
            dueReviews: .ten,
            weakness: .supported(.ziliao),
            political: .available,
            shenlun: .available
        )
        XCTAssertEqual(plan.tasks.map(\.kind), [.dueReview])
        XCTAssertLessThanOrEqual(plan.totalMinutes, 30)
    }

    func testDateKeyIsStableAndBeijingBased() {
        let key = DailyPlanBuilder.dateKey(for: .fixture, calendar: .beijingFixture)
        XCTAssertEqual(key, "2026-08-04")
    }
}
