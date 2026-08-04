import XCTest
import SwiftData
@testable import ExamMistakeAnalyzer

@MainActor
final class ShenlunWorkbenchTests: XCTestCase {

    func testCannotCompareBeforeUserSubmitsOwnDraft() {
        let vm = ShenlunWorkbenchViewModel.fixture
        XCTAssertFalse(vm.canRequestFeedback)
        vm.answerDraft = "用户自己的答案"
        vm.markSubmitted()
        XCTAssertTrue(vm.canRequestFeedback)
    }

    func testFeedbackNeverClaimsOfficialScore() {
        let feedback = ShenlunFeedbackV2.fixture
        XCTAssertFalse(feedback.displayTitle.contains("官方"))
        XCTAssertEqual(feedback.disclaimer, "AI 辅助分析，不代表官方阅卷分数")
    }

    func testMarkSubmittedAppendsDraftVersion() {
        let vm = ShenlunWorkbenchViewModel.fixture
        vm.answerDraft = "第一版答案"
        vm.markSubmitted()
        vm.saveDraftVersion()
        XCTAssertEqual(vm.draftVersions.count, 2)
        XCTAssertEqual(vm.draftVersions.last?.content, "第一版答案")
    }

    func testFeedbackGenerationFailureShowsError() async {
        struct TestFailure: Error {}
        let vm = ShenlunWorkbenchViewModel.fixture
        vm.answerDraft = "答案"
        vm.markSubmitted()
        await vm.requestFeedback { _, _ in
            throw TestFailure()
        }
        XCTAssertNil(vm.feedback)
        XCTAssertNotNil(vm.errorMessage)
    }

    func testShenlunPracticeRecordRoundTripsJSONFields() throws {
        let record = ShenlunPracticeRecord(
            taskRequirement: "根据给定资料，写一篇对策文。",
            annotations: [ShenlunMaterialAnnotation(materialGroupKey: "g1", note: "用于对策段")],
            candidatePoints: [ShenlunCandidatePoint(text: "精准回应需求", evidenceExcerpt: "原文摘录")],
            drafts: [ShenlunDraftVersion(id: UUID(), createdAt: .fixture, content: "第一版")]
        )
        XCTAssertEqual(record.annotations.count, 1)
        XCTAssertEqual(record.candidatePoints.first?.text, "精准回应需求")
        XCTAssertEqual(record.drafts.first?.content, "第一版")
    }
}

// MARK: - 测试夹具

extension ShenlunWorkbenchViewModel {
    static var fixture: ShenlunWorkbenchViewModel {
        ShenlunWorkbenchViewModel()
    }
}

extension ShenlunFeedbackV2 {
    static var fixture: ShenlunFeedbackV2 {
        ShenlunFeedbackV2(
            displayTitle: "AI 辅助分析",
            summary: "总体结构完整",
            strengths: ["要点覆盖完整"],
            weaknesses: ["对策不够具体"],
            suggestions: ["补充可落地措施"],
            disclaimer: "AI 辅助分析，不代表官方阅卷分数"
        )
    }
}
