import XCTest
@testable import ExamMistakeAnalyzer

@MainActor
final class TodayPlanViewModelTests: XCTestCase {

    func testRebuildReflectsEvidence() {
        let vm = TodayPlanViewModel(availableMinutes: 45)
        vm.updateEvidence(
            dueCount: 10,
            weakness: .supported(.ziliao),
            politicalAvailable: true,
            shenlunAvailable: true
        )
        XCTAssertEqual(vm.plan?.tasks.first?.kind, .dueReview)
        XCTAssertTrue(vm.plan?.tasks.contains { $0.kind == .weaknessDrill } == true)
        XCTAssertTrue(vm.plan?.tasks.contains { $0.kind == .politicalTopic } == true)
    }

    func testInsufficientDataRemovesWeakness() {
        let vm = TodayPlanViewModel(availableMinutes: 45)
        vm.updateEvidence(
            dueCount: 10,
            weakness: .insufficientData,
            politicalAvailable: false,
            shenlunAvailable: false
        )
        XCTAssertFalse(vm.plan?.tasks.contains { $0.kind == .weaknessDrill } == true)
        XCTAssertFalse(vm.plan?.tasks.contains { $0.kind == .politicalTopic } == true)
    }

    func testBudgetChangeRebuildsPlan() {
        let vm = TodayPlanViewModel(availableMinutes: 15)
        vm.updateEvidence(
            dueCount: 10,
            weakness: .supported(.ziliao),
            politicalAvailable: true,
            shenlunAvailable: true
        )
        XCTAssertLessThanOrEqual(vm.plan?.totalMinutes ?? 99, 15)
    }
}
