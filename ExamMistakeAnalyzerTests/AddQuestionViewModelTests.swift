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

    private func analysisV2Fixture() -> AIAnalysisV2 {
        AIAnalysisV2(
            diagnosis: AnalysisDiagnosis(
                errorCode: .keywordIgnored,
                thinkingCode: .evidenceSkipped,
                headline: "V2 分析已完成",
                evidence: ["忽略了题干关键词"],
                confidence: 0.8,
                missingInputs: []
            ),
            contrast: AnswerContrast(
                userChoice: "B",
                correctChoice: "A",
                decisiveDifference: "A 符合题干限定"
            ),
            solution: AnalysisSolution(key: "先核对限定词", steps: []),
            actions: [],
            knowledgeTags: ["审题"],
            trap: "忽略限定词",
            optionNotes: []
        )
    }

    private func analysisMetadataFixture() -> AnalysisRequestMetadata {
        AnalysisRequestMetadata(
            finishReason: "stop",
            promptTokens: 10,
            completionTokens: 20,
            requestID: "test-request",
            latencyMilliseconds: 30
        )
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

    func testSavingWithoutBackgroundSelectionStillRunsAnalysis() async throws {
        let gate = AnalysisGate()
        let analysisStarted = expectation(description: "前台分析已启动")
        let completion = AnalysisCompletionProbe()
        let vm = AddQuestionViewModel(analyzeQuestion: { _, _ in
            analysisStarted.fulfill()
            await gate.wait()
            return (AIAnalysisResult(), "前台分析结果")
        })
        let draft = QuestionDraft()
        draft.questionStem = "待分析题目"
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
            keychain: AnalysisKeychainStub()
        )
        settings.apiKey = "test-key"

        let saveTask = Task { @MainActor in
            let result = try await vm.saveValidDrafts(
                analyzeInBackground: false,
                storage: storage,
                settings: settings
            )
            await completion.markCompleted()
            return result
        }

        await fulfillment(of: [analysisStarted], timeout: 1)
        try await Task.sleep(nanoseconds: 50_000_000)
        let returnedBeforeAnalysisFinished = await completion.isCompleted
        XCTAssertFalse(returnedBeforeAnalysisFinished)

        await gate.open()
        _ = try await saveTask.value
        let returnedAfterAnalysisFinished = await completion.isCompleted
        XCTAssertTrue(returnedAfterAnalysisFinished)
        XCTAssertEqual(storage.fetchAll().first?.aiAnalysis, "前台分析结果")
    }

    func testSavingWithBackgroundSelectionReturnsBeforeAnalysisFinishes() async throws {
        let gate = AnalysisGate()
        let analysisStarted = expectation(description: "后台分析已启动")
        let saveReturned = expectation(description: "保存已返回")
        let vm = AddQuestionViewModel(analyzeQuestion: { _, _ in
            analysisStarted.fulfill()
            await gate.wait()
            return (AIAnalysisResult(), "后台分析结果")
        })
        let draft = QuestionDraft()
        draft.questionStem = "待后台分析题目"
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
            keychain: AnalysisKeychainStub()
        )
        settings.apiKey = "test-key"

        let saveTask = Task { @MainActor in
            defer { saveReturned.fulfill() }
            return try await vm.saveValidDrafts(
                analyzeInBackground: true,
                storage: storage,
                settings: settings
            )
        }

        await fulfillment(of: [analysisStarted], timeout: 1)
        await fulfillment(of: [saveReturned], timeout: 0.2)
        await gate.open()
        _ = try await saveTask.value

        let deadline = Date().addingTimeInterval(1)
        while storage.fetchAll().first?.analysisJobState != .succeeded,
              Date() < deadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(storage.fetchAll().first?.analysisJobState, .succeeded)
        XCTAssertEqual(storage.fetchAll().first?.aiAnalysis, "后台分析结果")
    }

    func testV2SavingWithoutBackgroundSelectionWaitsForAnalysis() async throws {
        let gate = AnalysisGate()
        let analysisStarted = expectation(description: "V2 前台分析已启动")
        let completion = AnalysisCompletionProbe()
        let expectedAnalysis = analysisV2Fixture()
        let metadata = analysisMetadataFixture()
        let vm = AddQuestionViewModel(
            analyzeV2: { _, _ in
                analysisStarted.fulfill()
                await gate.wait()
                return .valid(expectedAnalysis, metadata)
            },
            analysisMode: .v2
        )
        let draft = QuestionDraft()
        draft.questionStem = "V2 前台题目"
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
            keychain: AnalysisKeychainStub()
        )
        settings.apiKey = "test-key"

        let saveTask = Task { @MainActor in
            let result = try await vm.saveValidDrafts(
                analyzeInBackground: false,
                storage: storage,
                settings: settings
            )
            await completion.markCompleted()
            return result
        }

        await fulfillment(of: [analysisStarted], timeout: 1)
        try await Task.sleep(nanoseconds: 50_000_000)
        let returnedBeforeAnalysisFinished = await completion.isCompleted
        XCTAssertFalse(returnedBeforeAnalysisFinished)

        await gate.open()
        _ = try await saveTask.value
        XCTAssertEqual(storage.fetchAll().first?.analysisV2, expectedAnalysis)
    }

    func testV2SavingWithBackgroundSelectionReturnsBeforeAnalysisFinishes() async throws {
        let gate = AnalysisGate()
        let analysisStarted = expectation(description: "V2 后台分析已启动")
        let saveReturned = expectation(description: "V2 后台保存已返回")
        let expectedAnalysis = analysisV2Fixture()
        let metadata = analysisMetadataFixture()
        let vm = AddQuestionViewModel(
            analyzeV2: { _, _ in
                analysisStarted.fulfill()
                await gate.wait()
                return .valid(expectedAnalysis, metadata)
            },
            analysisMode: .v2
        )
        let draft = QuestionDraft()
        draft.questionStem = "V2 后台题目"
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
            keychain: AnalysisKeychainStub()
        )
        settings.apiKey = "test-key"

        let saveTask = Task { @MainActor in
            defer { saveReturned.fulfill() }
            return try await vm.saveValidDrafts(
                analyzeInBackground: true,
                storage: storage,
                settings: settings
            )
        }

        await fulfillment(of: [analysisStarted], timeout: 1)
        await fulfillment(of: [saveReturned], timeout: 0.2)
        await gate.open()
        _ = try await saveTask.value

        let deadline = Date().addingTimeInterval(1)
        while storage.fetchAll().first?.analysisJobState != .succeeded,
              Date() < deadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(storage.fetchAll().first?.analysisJobState, .succeeded)
        XCTAssertEqual(storage.fetchAll().first?.analysisV2, expectedAnalysis)
    }

    func testResumePendingJobsRestartsQueuedAndRunningRecords() async throws {
        var analyzedIDs: [UUID] = []
        let vm = AddQuestionViewModel(analyzeQuestion: { record, _ in
            analyzedIDs.append(record.id)
            return (AIAnalysisResult(), "恢复分析")
        })
        let queued = QuestionRecord(questionStem: "排队中的题目")
        queued.analysisJobState = .queued
        let running = QuestionRecord(questionStem: "中断执行的题目")
        running.analysisJobState = .running
        let succeeded = QuestionRecord(questionStem: "已完成的题目")
        succeeded.analysisJobState = .succeeded

        let container = try ModelContainer(
            for: QuestionRecord.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let storage = StorageService(context: container.mainContext)
        storage.insert([queued, running, succeeded])
        let settings = AppSettings(
            defaults: UserDefaults(suiteName: UUID().uuidString)!,
            keychain: AnalysisKeychainStub()
        )

        vm.resumePendingJobs(storage: storage, settings: settings)
        try await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertTrue(analyzedIDs.isEmpty)

        settings.apiKey = "test-key"

        vm.resumePendingJobs(storage: storage, settings: settings)
        vm.resumePendingJobs(storage: storage, settings: settings)

        let deadline = Date().addingTimeInterval(1)
        while (queued.analysisJobState != .succeeded || running.analysisJobState != .succeeded),
              Date() < deadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(Set(analyzedIDs), [queued.id, running.id])
        XCTAssertEqual(analyzedIDs.count, 2)
        XCTAssertEqual(queued.analysisJobState, .succeeded)
        XCTAssertEqual(running.analysisJobState, .succeeded)
        XCTAssertEqual(succeeded.analysisJobState, .succeeded)
    }

    func testV2ResumePendingJobsPersistsAnalysis() async throws {
        let expectedAnalysis = analysisV2Fixture()
        let metadata = analysisMetadataFixture()
        let vm = AddQuestionViewModel(
            analyzeV2: { _, _ in .valid(expectedAnalysis, metadata) },
            analysisMode: .v2
        )
        let queued = QuestionRecord(questionStem: "V2 待恢复题目")
        queued.analysisJobState = .queued
        let container = try ModelContainer(
            for: QuestionRecord.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let storage = StorageService(context: container.mainContext)
        storage.insert(queued)
        let settings = AppSettings(
            defaults: UserDefaults(suiteName: UUID().uuidString)!,
            keychain: AnalysisKeychainStub()
        )
        settings.apiKey = "test-key"

        vm.resumePendingJobs(storage: storage, settings: settings)

        let deadline = Date().addingTimeInterval(1)
        while queued.analysisJobState != .succeeded, Date() < deadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(queued.analysisJobState, .succeeded)
        XCTAssertEqual(queued.analysisV2, expectedAnalysis)
    }

    func testCancellingQueuedAnalysisPersistsCancelledState() async throws {
        let gate = AnalysisGate()
        let analysisStarted = expectation(description: "前三个后台任务已启动")
        analysisStarted.expectedFulfillmentCount = 3
        var analysisCalls = 0
        let vm = AddQuestionViewModel(analyzeQuestion: { _, _ in
            analysisCalls += 1
            analysisStarted.fulfill()
            await gate.wait()
            return (AIAnalysisResult(), "后台分析")
        })
        let records = (0..<4).map { index in
            let record = QuestionRecord(questionStem: "题目 \(index)")
            record.analysisJobState = .queued
            return record
        }
        let container = try ModelContainer(
            for: QuestionRecord.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let storage = StorageService(context: container.mainContext)
        storage.insert(records)

        vm.enqueueAnalysis(records: records, settings: AppSettings(), storage: storage)
        await fulfillment(of: [analysisStarted], timeout: 1)
        vm.cancelAnalysis(recordID: records[3].id)
        try await Task.sleep(nanoseconds: 20_000_000)

        XCTAssertEqual(records[3].analysisJobState, .cancelled)

        await gate.open()
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(analysisCalls, 3)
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
            traceSource: { _, _, subtype, _, _ in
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
            traceSource: { _, _, _, _, _ in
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
            traceSource: { _, _, _, _, _ in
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
            traceSource: { _, _, _, _, _ in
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
            traceSource: { _, _, _, _, _ in throw TraceFailure() }
        )
        vm.addImages([PlatformImage()])

        await vm.recognize(draft: vm.drafts[0], settings: AppSettings())

        XCTAssertEqual(vm.drafts[0].recognitionState, .recognized)
        XCTAssertEqual(vm.drafts[0].sourceTraceResult.status, .failed)
        XCTAssertNotNil(vm.makeRecordsForSaving())
    }
}

private actor AnalysisGate {
    private var isOpen = false
    private var continuations: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { continuations.append($0) }
    }

    func open() {
        isOpen = true
        let pending = continuations
        continuations.removeAll()
        pending.forEach { $0.resume() }
    }
}

private actor AnalysisCompletionProbe {
    private(set) var isCompleted = false

    func markCompleted() {
        isCompleted = true
    }
}

private final class AnalysisKeychainStub: KeychainStoring {
    private var storage: [String: String] = [:]

    func save(_ value: String, for key: String) -> Bool {
        storage[key] = value
        return true
    }

    func load(_ key: String) -> String? {
        storage[key]
    }

    func delete(_ key: String) -> Bool {
        storage.removeValue(forKey: key) != nil
    }
}
