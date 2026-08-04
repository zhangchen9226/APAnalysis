import XCTest
@testable import ExamMistakeAnalyzer

@MainActor
final class QuestionCaptureStateTests: XCTestCase {

    func testOneInvalidDraftDoesNotBlockSavingValidDrafts() {
        let vm = AddQuestionViewModel.fixture(valid: 2, invalid: 1)
        let result = vm.prepareSave()
        XCTAssertEqual(result.validRecords.count, 2)
        XCTAssertEqual(result.invalidDraftIndexes, [2])
    }

    func testSavingDoesNotRequireAnyAPIKey() async throws {
        let vm = AddQuestionViewModel.fixture(valid: 1, hasDeepSeekKey: false)
        let result = try await vm.saveValidDrafts(analyzeAfterSave: false)
        XCTAssertEqual(result.savedCount, 1)
    }

    func testManualCorrectionAfterRecognitionFailureIsValid() {
        let draft = QuestionDraft(image: nil)
        draft.recognitionState = .failed("OCR 失败")
        draft.questionStem = "手动补录的题干"
        XCTAssertEqual(draft.validity, .valid)
    }

    func testRecognizedEmptyStemIsInvalid() {
        let draft = QuestionDraft(image: nil)
        draft.recognitionState = .recognized
        XCTAssertEqual(draft.validity, .invalid(reason: "识别完成但题干为空"))
    }

    func testCaptureStepsAreOrdered() {
        XCTAssertEqual(CaptureStep.importStep.stepIndex, 0)
        XCTAssertEqual(CaptureStep.verify(index: 0).stepIndex, 1)
        XCTAssertEqual(CaptureStep.save.stepIndex, 2)
    }
}

// MARK: - 测试夹具

extension AddQuestionViewModel {
    static func fixture(valid: Int, invalid: Int, hasDeepSeekKey: Bool = true) -> AddQuestionViewModel {
        let vm = AddQuestionViewModel()
        for index in 0..<valid {
            let draft = QuestionDraft(image: nil)
            draft.questionStem = "有效题干 \(index)"
            draft.recognitionState = .recognized
            vm.drafts.append(draft)
        }
        for _ in 0..<invalid {
            let draft = QuestionDraft(image: nil)
            draft.recognitionState = .recognized
            vm.drafts.append(draft)
        }
        return vm
    }
}
