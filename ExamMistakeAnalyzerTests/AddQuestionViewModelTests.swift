import XCTest
import SwiftData
@testable import ExamMistakeAnalyzer

@MainActor
final class AddQuestionViewModelTests: XCTestCase {
    private enum TestError: Error { case recognition }

    private func result(stem: String) -> VisionOCRResult {
        let json = "{\"stem\":\"\(stem)\",\"optionA\":\"A-\(stem)\",\"optionB\":\"B-\(stem)\",\"optionC\":\"C-\(stem)\",\"optionD\":\"D-\(stem)\",\"optionE\":\"\",\"rawText\":\"整理-\(stem)\"}"
        return try! JSONDecoder().decode(VisionOCRResult.self, from: Data(json.utf8))
    }

    private func clozeResult() -> VisionOCRResult {
        let json = """
        {"stem":"依次填入画横线部分最恰当的一项：基层治理要深入一线倾听群众声音，才能让公共服务更加精准有效。____",
         "optionA":"精准","optionB":"精细","optionC":"精确","optionD":"精密",
         "questionSubtype":"cloze","rawText":"原文"}
        """
        return try! JSONDecoder().decode(VisionOCRResult.self, from: Data(json.utf8))
    }

    func testDraftsKeepIndependentFieldsAndInputOrder() {
        let first = PlatformImage()
        let second = PlatformImage()
        let vm = AddQuestionViewModel()

        vm.addImages([first, second])
        vm.drafts[0].questionStem = "第一题"
        vm.drafts[1].questionStem = "第二题"
        vm.drafts[0].questionType = .ziliao
        vm.drafts[1].questionType = .panduan

        XCTAssertTrue(vm.drafts[0].image === first)
        XCTAssertTrue(vm.drafts[1].image === second)
        XCTAssertEqual(vm.drafts.map(\.questionStem), ["第一题", "第二题"])
        XCTAssertEqual(vm.drafts.map(\.questionType), [.ziliao, .panduan])
    }

    func testBatchAnalyzeRequiresEveryDraftToBeRecognizedAndNonempty() {
        let vm = AddQuestionViewModel()
        vm.addImages([PlatformImage(), PlatformImage()])
        vm.drafts[0].questionStem = "有效题干"
        vm.drafts[0].recognitionState = .recognized
        vm.drafts[1].questionStem = ""
        vm.drafts[1].recognitionState = .failed("识别失败")

        XCTAssertFalse(vm.canBatchAnalyze)
        XCTAssertEqual(vm.invalidDraftNumbers, [2])

        vm.drafts[1].questionStem = "补录题干"
        vm.drafts[1].recognitionState = .recognized

        XCTAssertTrue(vm.canBatchAnalyze)
        XCTAssertEqual(vm.invalidDraftNumbers, [])
    }

    func testBatchRecognitionContinuesAfterFailureAndRetriesOnlyFailedDraft() async {
        let images = [PlatformImage(), PlatformImage(), PlatformImage()]
        var ocrCalls: [ObjectIdentifier] = []
        var shouldFailSecond = true
        let vm = AddQuestionViewModel(
            recognizeText: { image in
                ocrCalls.append(ObjectIdentifier(image))
                if image === images[1], shouldFailSecond { throw TestError.recognition }
                return image === images[0] ? "一" : image === images[1] ? "二" : "三"
            },
            structureQuestion: { [self] text, _ in result(stem: text) }
        )
        vm.addImages(images)

        await vm.recognizeAll(settings: AppSettings())

        XCTAssertEqual(ocrCalls, images.map(ObjectIdentifier.init))
        XCTAssertEqual(vm.drafts[0].recognitionState, .recognized)
        if case .failed = vm.drafts[1].recognitionState {} else { XCTFail("第二题应失败") }
        XCTAssertEqual(vm.drafts[2].recognitionState, .recognized)
        XCTAssertEqual(vm.drafts[2].questionStem, "三")

        shouldFailSecond = false
        ocrCalls.removeAll()
        await vm.recognize(draft: vm.drafts[1], settings: AppSettings())

        XCTAssertEqual(ocrCalls, [ObjectIdentifier(images[1])])
        XCTAssertEqual(vm.drafts[1].recognitionState, .recognized)
        XCTAssertEqual(vm.drafts[1].questionStem, "二")
    }

    func testAddAndRecognizeStartsRecognitionForNewImages() async {
        let images = [PlatformImage(), PlatformImage()]
        var calls = 0
        let vm = AddQuestionViewModel(
            recognizeText: { _ in
                calls += 1
                return "题目\(calls)"
            },
            structureQuestion: { [self] text, _ in result(stem: text) }
        )

        await vm.addAndRecognize(images, settings: AppSettings())

        XCTAssertEqual(calls, 2)
        XCTAssertEqual(vm.drafts.map(\.recognitionState), [.recognized, .recognized])
        XCTAssertEqual(vm.drafts.map(\.questionStem), ["题目1", "题目2"])
    }

    func testBatchRecordsPreserveDraftOrderAndFields() {
        let vm = AddQuestionViewModel()
        vm.addImages([PlatformImage(), PlatformImage()])
        for (index, draft) in vm.drafts.enumerated() {
            draft.recognitionState = .recognized
            draft.questionStem = "题目\(index + 1)"
            draft.optionA = "选项A\(index + 1)"
            draft.questionType = index == 0 ? .shuliang : .changshi
            draft.correctAnswer = index == 0 ? "a" : "b"
            draft.userAnswer = index == 0 ? "c" : "d"
            draft.userReason = "理由\(index + 1)"
            draft.difficulty = index + 2
            draft.tags = ["标签\(index + 1)"]
        }

        let records = vm.makeRecordsForSaving()

        XCTAssertEqual(records?.map(\.questionStem), ["题目1", "题目2"])
        XCTAssertEqual(records?.map(\.questionType), [QuestionType.shuliang.rawValue, QuestionType.changshi.rawValue])
        XCTAssertEqual(records?.map(\.correctAnswer), ["A", "B"])
        XCTAssertEqual(records?.map(\.userAnswer), ["C", "D"])
        XCTAssertEqual(records?.map(\.tags), [["标签1"], ["标签2"]])
    }

    func testBatchRecordsRejectInvalidDraft() {
        let vm = AddQuestionViewModel()
        vm.addImages([PlatformImage()])
        vm.drafts[0].recognitionState = .failed("失败")
        vm.drafts[0].questionStem = "手动题干"

        XCTAssertNil(vm.makeRecordsForSaving())
        XCTAssertNotNil(vm.errorMessage)
    }

    func testBatchAnalysisContinuesAfterOneFailure() async throws {
        var analyzed: [String] = []
        let vm = AddQuestionViewModel(analyzeQuestion: { record, _ in
            analyzed.append(record.questionStem)
            if record.questionStem == "题目2" { throw TestError.recognition }
            return (AIAnalysisResult(), "分析-\(record.questionStem)")
        })
        let records = (1...3).map { QuestionRecord(questionStem: "题目\($0)") }
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: QuestionRecord.self, configurations: configuration)
        let storage = StorageService(context: container.mainContext)

        let summary = await vm.analyze(records: records, settings: AppSettings(), storage: storage)

        XCTAssertEqual(analyzed, ["题目1", "题目2", "题目3"])
        XCTAssertEqual(summary.successCount, 2)
        XCTAssertEqual(summary.failureCount, 1)
        XCTAssertEqual(records[0].aiAnalysis, "分析-题目1")
        XCTAssertEqual(records[2].aiAnalysis, "分析-题目3")
    }

    func testRecognizedClozeAutomaticallyTracesAndPersistsResult() async {
        var traceCalls = 0
        let traced = SourceTraceResult(
            status: .confirmed,
            sourceTitle: "原文",
            sourceURL: "https://example.com/original",
            checkedAt: .now
        )
        let vm = AddQuestionViewModel(
            recognizeText: { _ in "OCR" },
            structureQuestion: { [self] _, _ in clozeResult() },
            hasSearchConfiguration: { _ in true },
            traceSource: { _, _, subtype, _ in
                traceCalls += 1
                XCTAssertEqual(subtype, .cloze)
                return traced
            }
        )
        vm.addImages([PlatformImage()])

        await vm.recognize(draft: vm.drafts[0], settings: AppSettings())
        let record = vm.drafts[0].buildRecord()

        XCTAssertEqual(traceCalls, 1)
        XCTAssertEqual(vm.drafts[0].recognitionState, .recognized)
        XCTAssertEqual(vm.drafts[0].sourceTraceResult, traced)
        XCTAssertEqual(record.sourceTraceResult, traced)
    }

    func testMissingSearchConfigurationDoesNotFailRecognition() async {
        var traceCalls = 0
        let vm = AddQuestionViewModel(
            recognizeText: { _ in "OCR" },
            structureQuestion: { [self] _, _ in clozeResult() },
            hasSearchConfiguration: { _ in false },
            traceSource: { _, _, _, _ in
                traceCalls += 1
                return SourceTraceResult(status: .confirmed)
            }
        )
        vm.addImages([PlatformImage()])

        await vm.recognize(draft: vm.drafts[0], settings: AppSettings())

        XCTAssertEqual(traceCalls, 0)
        XCTAssertEqual(vm.drafts[0].recognitionState, .recognized)
        XCTAssertEqual(vm.drafts[0].sourceTraceResult.status, .missingConfiguration)
    }

    func testOrdinaryRecognitionMakesNoSourceTraceCall() async {
        var traceCalls = 0
        let vm = AddQuestionViewModel(
            recognizeText: { _ in "OCR" },
            structureQuestion: { [self] _, _ in result(stem: "这段文字意在说明什么？") },
            hasSearchConfiguration: { _ in true },
            traceSource: { _, _, _, _ in
                traceCalls += 1
                return SourceTraceResult(status: .confirmed)
            }
        )
        vm.addImages([PlatformImage()])

        await vm.recognize(draft: vm.drafts[0], settings: AppSettings())

        XCTAssertEqual(traceCalls, 0)
        XCTAssertEqual(vm.drafts[0].sourceTraceResult.status, .notApplicable)
    }

    func testManualNonLanguageTypeDisablesAutomaticTrace() async {
        var traceCalls = 0
        let vm = AddQuestionViewModel(
            recognizeText: { _ in "OCR" },
            structureQuestion: { [self] _, _ in clozeResult() },
            hasSearchConfiguration: { _ in true },
            traceSource: { _, _, _, _ in
                traceCalls += 1
                return SourceTraceResult(status: .confirmed)
            }
        )
        vm.addImages([PlatformImage()])
        vm.drafts[0].questionType = .panduan

        await vm.recognize(draft: vm.drafts[0], settings: AppSettings())

        XCTAssertEqual(traceCalls, 0)
        XCTAssertEqual(vm.drafts[0].sourceTraceResult.status, .notApplicable)
    }

    func testTraceFailureDoesNotFailRecognitionOrSaving() async {
        struct TraceFailure: Error {}
        let vm = AddQuestionViewModel(
            recognizeText: { _ in "OCR" },
            structureQuestion: { [self] _, _ in clozeResult() },
            hasSearchConfiguration: { _ in true },
            traceSource: { _, _, _, _ in throw TraceFailure() }
        )
        vm.addImages([PlatformImage()])

        await vm.recognize(draft: vm.drafts[0], settings: AppSettings())

        XCTAssertEqual(vm.drafts[0].recognitionState, .recognized)
        XCTAssertEqual(vm.drafts[0].sourceTraceResult.status, .failed)
        XCTAssertNotNil(vm.makeRecordsForSaving())
    }
}
