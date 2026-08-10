import XCTest
import SwiftData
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
        var analysisCalls = 0
        let vm = AddQuestionViewModel(analyzeQuestion: { _, _ in
            analysisCalls += 1
            return (AIAnalysisResult(), "不应产生的分析")
        })
        let draft = QuestionDraft(image: nil)
        draft.questionStem = "无 Key 也要保存"
        draft.correctAnswer = "A"
        draft.userAnswer = "B"
        vm.drafts = [draft]
        let container = try ModelContainer(
            for: QuestionRecord.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let storage = StorageService(context: container.mainContext)
        let settings = AppSettings(
            defaults: UserDefaults(suiteName: UUID().uuidString)!,
            keychain: EmptyAnalysisKeychainStub()
        )

        let result = try await vm.saveValidDrafts(
            analyzeInBackground: false,
            storage: storage,
            settings: settings
        )

        XCTAssertEqual(result.savedCount, 1)
        XCTAssertEqual(storage.count(), 1)
        XCTAssertEqual(analysisCalls, 0)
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
    static func fixture(valid: Int, invalid: Int) -> AddQuestionViewModel {
        let vm = AddQuestionViewModel()
        for index in 0..<valid {
            let draft = QuestionDraft(image: nil)
            draft.questionStem = "有效题干 \(index)"
            draft.recognitionState = .recognized
            draft.correctAnswer = "A"
            draft.userAnswer = "B"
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

private final class EmptyAnalysisKeychainStub: KeychainStoring {
    func save(_: String, for _: String) -> Bool { true }
    func load(_: String) -> String? { nil }
    func delete(_: String) -> Bool { true }
}
