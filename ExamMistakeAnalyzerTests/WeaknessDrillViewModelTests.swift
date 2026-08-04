import XCTest
@testable import ExamMistakeAnalyzer

@MainActor
final class WeaknessDrillViewModelTests: XCTestCase {

    func testAnswerIsHiddenUntilSubmission() {
        let vm = WeaknessDrillViewModel.fixture
        XCTAssertNil(vm.visibleAnswer(for: 0))
        vm.choose(option: "B", for: 0)
        vm.submit(question: 0)
        XCTAssertNotNil(vm.visibleAnswer(for: 0))
    }

    func testFinishSessionComputesResult() {
        let vm = WeaknessDrillViewModel.fixture
        vm.choose(option: "B", for: 0)
        vm.submit(question: 0)
        vm.finishSession()
        XCTAssertEqual(vm.sessionResult?.attemptedCount, 1)
        XCTAssertEqual(vm.sessionResult?.correctCount, 1)
        XCTAssertEqual(vm.sessionResult?.targetErrorCodes, ["关键词忽略"])
    }

    func testWrongAnswerCountsIncorrect() {
        let vm = WeaknessDrillViewModel.fixture
        vm.choose(option: "A", for: 0)
        vm.submit(question: 0)
        vm.finishSession()
        XCTAssertEqual(vm.sessionResult?.correctCount, 0)
    }
}

// MARK: - 测试夹具

extension WeaknessDrillViewModel {
    static var fixture: WeaknessDrillViewModel {
        let vm = WeaknessDrillViewModel()
        vm.questions = [
            PracticeQuestionV2(
                id: "q1",
                stem: "（合成题）题干",
                options: ["A. 甲", "B. 乙", "C. 丙", "D. 丁"],
                correctAnswer: "B",
                userResponse: nil,
                explanation: "解析",
                targetErrorCode: "关键词忽略"
            )
        ]
        return vm
    }
}
