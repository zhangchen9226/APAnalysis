import Foundation
import Combine

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

enum RecognitionState: Equatable {
    case pending
    case recognizing
    case recognized
    case failed(String)

    var isRecognized: Bool {
        if case .recognized = self { return true }
        return false
    }
}

struct BatchAnalysisSummary: Equatable {
    var successCount = 0
    var failureCount = 0
}

@MainActor
final class QuestionDraft: ObservableObject, Identifiable {
    let id: UUID
    /// 可选：粘贴/手动录入的草稿可以没有图片。
    let image: PlatformImage?

    @Published var ocrRawText = ""
    @Published var questionStem = ""
    @Published var optionA = ""
    @Published var optionB = ""
    @Published var optionC = ""
    @Published var optionD = ""
    @Published var optionE = ""
    @Published var questionType: QuestionType = .yuyan
    @Published var correctAnswer = ""
    @Published var userAnswer = ""
    @Published var userReason = ""
    @Published var difficulty = 3
    @Published var tags: [String] = []
    @Published var recognitionState: RecognitionState = .pending
    @Published var questionSubtype: QuestionSubtype?
    @Published var sourceTraceResult = SourceTraceResult(status: .pending)
    /// 每题的 AI 分析状态（草稿期展示用）。
    @Published var analysisJobState: AnalysisJobState = .none

    init(id: UUID = UUID(), image: PlatformImage? = nil) {
        self.id = id
        self.image = image
    }

    var hasQuestionStem: Bool {
        !questionStem.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var hasAnswerSelection: Bool {
        !correctAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !userAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 保存有效性：题干非空即有效（识别失败但用户已手动补录也算有效）。
    var validity: DraftValidity {
        let trimmed = questionStem.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return .valid
        }
        switch recognitionState {
        case .recognized:
            return .invalid(reason: "识别完成但题干为空")
        case .failed(let message):
            return .needsReview(reason: "识别失败：\(message)")
        case .pending, .recognizing:
            return .needsReview(reason: "等待识别或手动补录")
        }
    }

    /// 录题保存还要求答案信息完整；保留 `validity` 的题干语义供识别/分析流程使用。
    var captureValidity: DraftValidity {
        guard validity == .valid else { return validity }
        if correctAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .needsReview(reason: "未选正确答案")
        }
        if userAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .needsReview(reason: "未选本次作答")
        }
        return .valid
    }

    func buildRecord(persistImage: Bool = true) -> QuestionRecord {
        var fileName: String?
        if persistImage,
           let image,
           let data = PlatformImageBridge.jpegData(image, compressionQuality: 0.7) {
            fileName = ImageFileStorage.shared.save(data: data)
        }
        let record = QuestionRecord(
            id: id,
            imageFileName: fileName,
            ocrRawText: ocrRawText,
            questionStem: questionStem.trimmingCharacters(in: .whitespacesAndNewlines),
            optionA: optionA,
            optionB: optionB,
            optionC: optionC,
            optionD: optionD,
            optionE: optionE.isEmpty ? nil : optionE,
            correctAnswer: correctAnswer.uppercased(),
            userAnswer: userAnswer.uppercased(),
            userReason: userReason,
            questionType: questionType.rawValue,
            difficulty: difficulty,
            tags: tags
        )
        record.applySourceTrace(sourceTraceResult)
        return record
    }
}

/// 添加错题页面状态机：导入后立即作答，OCR 在后台回填，保存后再启动溯源与可选分析。
@MainActor
final class AddQuestionViewModel: ObservableObject {

    typealias RecognizeText = (PlatformImage) async throws -> String
    typealias StructureQuestion = (String, AppSettings) async throws -> VisionOCRResult
    typealias AnalyzeQuestion = @MainActor (QuestionRecord, AppSettings) async throws -> (AIAnalysisResult, String)
    typealias AnalyzeV2 = (AnalysisInput, AppSettings) async throws -> AnalysisOutcome
    typealias HasSearchConfiguration = (AppSettings) -> Bool
    typealias TraceSource = (String, [String], QuestionSubtype?, String?, AppSettings) async throws -> SourceTraceResult

    @Published var drafts: [QuestionDraft] = []
    @Published var captureStep: CaptureStep = .importStep {
        didSet { scheduleDraftAutosave() }
    }
    @Published var isSaving = false
    @Published var savedResult: CaptureSaveResult?
    @Published var isRecognizingBatch = false
    @Published var recognitionProgress = 0
    @Published var isAnalyzing = false
    @Published var analysisProgress = 0
    @Published var errorMessage: String?

    /// 由组合根注入；默认 legacy，与生产开关一致。
    var analysisMode: AppComposition.AnalysisMode = .legacy
    var featureFlags = FeatureFlags()

    private let recognizeText: RecognizeText
    private let structureQuestion: StructureQuestion
    private let analyzeQuestion: AnalyzeQuestion
    private let analyzeV2: AnalyzeV2
    private let hasSearchConfiguration: HasSearchConfiguration
    private let traceSource: TraceSource
    private var draftSubscriptions: [UUID: AnyCancellable] = [:]
    private var captureDraftStore: QuestionCaptureDraftStore?
    private var draftAutosaveTask: Task<Void, Never>?
    private var draftPersistenceEnabled = false
    private var isRestoringDraft = false

    init(
        recognizeText: @escaping RecognizeText = { image in
            try await OCRService().recognizeText(from: image)
        },
        structureQuestion: @escaping StructureQuestion = { text, settings in
            try await settings.makeDeepSeekService().structureQuestion(
                ocrText: text,
                model: settings.modelName
            )
        },
        hasSearchConfiguration: @escaping HasSearchConfiguration = { $0.hasBaiduSearchAPIKey },
        traceSource: @escaping TraceSource = { stem, options, subtype, correctOption, settings in
            try await settings.makeSourceTracingService().trace(
                stem: stem,
                options: options,
                aiSubtype: subtype,
                correctOption: correctOption
            )
        },
        analyzeQuestion: @escaping AnalyzeQuestion = { record, settings in
            try await settings.makeDeepSeekService().analyzeQuestion(record: record)
        },
        analyzeV2: @escaping AnalyzeV2 = { input, settings in
            try await AnalysisService(client: settings.makeDeepSeekService()).analyze(input: input)
        },
        analysisMode: AppComposition.AnalysisMode = .legacy,
        featureFlags: FeatureFlags = FeatureFlags()
    ) {
        self.recognizeText = recognizeText
        self.structureQuestion = structureQuestion
        self.hasSearchConfiguration = hasSearchConfiguration
        self.traceSource = traceSource
        self.analyzeQuestion = analyzeQuestion
        self.analyzeV2 = analyzeV2
        self.analysisMode = analysisMode
        self.featureFlags = featureFlags
    }

    /// 从组合根同步分析/溯源模式。
    func configure(from composition: AppComposition) {
        analysisMode = composition.analysisMode
        featureFlags = composition.flags
    }

    func addImages(_ images: [PlatformImage]) {
        let additions = images.map { QuestionDraft(image: $0) }
        for draft in additions {
            observe(draft)
            if let image = draft.image {
                captureDraftStore?.saveImage(image, id: draft.id)
            }
        }
        drafts.append(contentsOf: additions)
        scheduleDraftAutosave()
    }

    func addManualDraft() -> Int {
        let draft = QuestionDraft(image: nil)
        observe(draft)
        drafts.append(draft)
        scheduleDraftAutosave()
        return drafts.count - 1
    }

    private func observe(_ draft: QuestionDraft) {
        draftSubscriptions[draft.id] = draft.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
            Task { @MainActor [weak self] in
                self?.scheduleDraftAutosave()
            }
        }
    }

    // MARK: - 录题草稿持久化

    func enableDraftPersistence(store: QuestionCaptureDraftStore = .shared) {
        captureDraftStore = store
        draftPersistenceEnabled = true
    }

    /// 恢复上次未完成的录题；识别中的任务恢复为等待状态，由页面重新启动识别。
    @discardableResult
    func restoreCaptureDraft() -> Bool {
        guard let store = captureDraftStore,
              let snapshot = store.load() else { return false }

        isRestoringDraft = true
        draftAutosaveTask?.cancel()
        draftSubscriptions.removeAll()
        drafts = snapshot.items.map { item in
            let draft = QuestionDraft(
                id: item.id,
                image: item.hasImage ? store.loadImage(id: item.id) : nil
            )
            draft.ocrRawText = item.ocrRawText
            draft.questionStem = item.questionStem
            draft.optionA = item.optionA
            draft.optionB = item.optionB
            draft.optionC = item.optionC
            draft.optionD = item.optionD
            draft.optionE = item.optionE
            draft.questionType = item.questionType
            draft.correctAnswer = item.correctAnswer
            draft.userAnswer = item.userAnswer
            draft.userReason = item.userReason
            draft.difficulty = item.difficulty
            draft.tags = item.tags
            switch item.recognitionStatus {
            case "recognized":
                draft.recognitionState = .recognized
            case "failed":
                draft.recognitionState = .failed(item.recognitionError ?? "识别失败")
            default:
                draft.recognitionState = .pending
            }
            draft.questionSubtype = item.questionSubtype
            draft.sourceTraceResult = item.sourceTraceResult
            observe(draft)
            return draft
        }
        captureStep = restoredStep(snapshot.step)
        isRestoringDraft = false
        return !drafts.isEmpty
    }

    var hasPendingRecognitionAfterRestore: Bool {
        drafts.contains { draft in
            draft.image != nil && draft.recognitionState == .pending
        }
    }

    @discardableResult
    func persistCaptureDraftImmediately() -> Bool {
        guard draftPersistenceEnabled, let store = captureDraftStore else { return true }
        draftAutosaveTask?.cancel()
        guard !drafts.isEmpty else {
            store.clear()
            return true
        }
        do {
            try store.save(makeCaptureSnapshot())
            return true
        } catch {
            errorMessage = "草稿保存失败：\(error.localizedDescription)"
            return false
        }
    }

    func discardCaptureDraft() {
        draftAutosaveTask?.cancel()
        draftPersistenceEnabled = false
        captureDraftStore?.clear()
        draftSubscriptions.removeAll()
        drafts.removeAll()
        captureStep = .importStep
    }

    private func scheduleDraftAutosave() {
        guard draftPersistenceEnabled, !isRestoringDraft else { return }
        draftAutosaveTask?.cancel()
        draftAutosaveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            _ = self?.persistCaptureDraftImmediately()
        }
    }

    private func makeCaptureSnapshot(
        drafts snapshotDrafts: [QuestionDraft]? = nil,
        step snapshotStep: CaptureStep? = nil
    ) -> QuestionCaptureDraftSnapshot {
        let selectedDrafts = snapshotDrafts ?? drafts
        let items = selectedDrafts.map { draft in
            let status: String
            let recognitionError: String?
            switch draft.recognitionState {
            case .recognized:
                status = "recognized"
                recognitionError = nil
            case .failed(let message):
                status = "failed"
                recognitionError = message
            case .pending, .recognizing:
                status = "pending"
                recognitionError = nil
            }
            return QuestionCaptureDraftSnapshot.Item(
                id: draft.id,
                hasImage: draft.image != nil,
                ocrRawText: draft.ocrRawText,
                questionStem: draft.questionStem,
                optionA: draft.optionA,
                optionB: draft.optionB,
                optionC: draft.optionC,
                optionD: draft.optionD,
                optionE: draft.optionE,
                questionType: draft.questionType,
                correctAnswer: draft.correctAnswer,
                userAnswer: draft.userAnswer,
                userReason: draft.userReason,
                difficulty: draft.difficulty,
                tags: draft.tags,
                recognitionStatus: status,
                recognitionError: recognitionError,
                questionSubtype: draft.questionSubtype,
                sourceTraceResult: draft.sourceTraceResult
            )
        }
        return QuestionCaptureDraftSnapshot(
            step: persistedStep(snapshotStep ?? captureStep),
            items: items
        )
    }

    private func persistedStep(_ step: CaptureStep) -> QuestionCaptureDraftSnapshot.Step {
        switch step {
        case .importStep:
            return .init(kind: .importStep, index: nil)
        case .answer(let index):
            return .init(kind: .answer, index: index)
        case .verify(let index):
            return .init(kind: .verify, index: index)
        case .save:
            return .init(kind: .save, index: nil)
        }
    }

    private func restoredStep(_ step: QuestionCaptureDraftSnapshot.Step) -> CaptureStep {
        switch step.kind {
        case .importStep:
            return .importStep
        case .answer:
            let index = min(max(step.index ?? 0, 0), max(drafts.count - 1, 0))
            return .answer(index: index)
        case .verify:
            let index = min(max(step.index ?? 0, 0), max(drafts.count - 1, 0))
            return .verify(index: index)
        case .save:
            return .save
        }
    }

    func addAndRecognize(_ images: [PlatformImage], settings: AppSettings) async {
        addImages(images)
        await recognizeAll(settings: settings)
    }

    var invalidDraftNumbers: [Int] {
        drafts.enumerated().compactMap { index, draft in
            draft.recognitionState.isRecognized && draft.hasQuestionStem ? nil : index + 1
        }
    }

    var canBatchAnalyze: Bool {
        !drafts.isEmpty && invalidDraftNumbers.isEmpty
    }

    var hasDraftsToRecognize: Bool {
        drafts.contains { !$0.recognitionState.isRecognized }
    }

    func recognizeAll(settings: AppSettings) async {
        guard !isRecognizingBatch else { return }
        isRecognizingBatch = true
        recognitionProgress = drafts.filter { $0.recognitionState.isRecognized }.count
        defer { isRecognizingBatch = false }

        for draft in drafts where !draft.recognitionState.isRecognized && draft.image != nil {
            await recognize(draft: draft, settings: settings)
            recognitionProgress += 1
        }
    }

    func recognize(draft: QuestionDraft, settings: AppSettings) async {
        guard let image = draft.image else {
            draft.recognitionState = .failed("没有图片可识别")
            return
        }
        draft.recognitionState = .recognizing
        do {
            let text = try await recognizeText(image)
            draft.ocrRawText = text
            let result = try await structureQuestion(text, settings)
            draft.ocrRawText = result.rawText.isEmpty ? text : result.rawText
            draft.questionStem = result.stem.isEmpty ? draft.ocrRawText : result.stem
            draft.optionA = result.optionA
            draft.optionB = result.optionB
            draft.optionC = result.optionC
            draft.optionD = result.optionD
            draft.optionE = result.optionE ?? ""
            draft.questionSubtype = result.questionSubtype
            draft.recognitionState = .recognized
            // 最终溯源绑定已保存记录 ID；草稿阶段不再启动可能丢结果的临时网络任务。
            markTraceApplicability(draft: draft)
        } catch {
            draft.recognitionState = .failed(error.localizedDescription)
        }
    }

    private func markTraceApplicability(draft: QuestionDraft) {
        let options = [draft.optionA, draft.optionB, draft.optionC, draft.optionD, draft.optionE]
        let isApplicable = draft.questionType == .yuyan
            && SourceTraceEngine.isCloze(
                stem: draft.questionStem,
                options: options,
                aiSubtype: draft.questionSubtype
            )
        draft.sourceTraceResult = SourceTraceResult(
            status: isApplicable ? .pending : .notApplicable
        )
    }

    func makeRecordsForSaving() -> [QuestionRecord]? {
        guard canBatchAnalyze else {
            errorMessage = invalidDraftNumbers.isEmpty
                ? "请先添加并识别题目图片"
                : "请先处理第 \(invalidDraftNumbers.map(String.init).joined(separator: "、")) 题"
            return nil
        }
        errorMessage = nil
        return drafts.map { $0.buildRecord() }
    }

    // MARK: - 保存准备

    /// 只把有效题放入保存清单；无效/待处理草稿不阻塞其余题。
    func prepareSave(persistImages: Bool = false) -> SavePreparation {
        var result = SavePreparation()
        for (index, draft) in drafts.enumerated() {
            switch draft.captureValidity {
            case .valid:
                result.validRecords.append(draft.buildRecord(persistImage: persistImages))
            case .needsReview:
                result.needsReviewIndexes.append(index)
            case .invalid:
                result.invalidDraftIndexes.append(index)
            }
        }
        return result
    }

    /// 原子保存有效题；有 API Key 时总会分析，参数只决定前台等待或后台排队。
    func saveValidDrafts(
        analyzeInBackground: Bool,
        storage: StorageService? = nil,
        settings: AppSettings? = nil
    ) async throws -> CaptureSaveResult {
        isSaving = true
        defer { isSaving = false }
        let preparation = prepareSave(persistImages: true)
        let records = preparation.validRecords
        let createdFiles = records.compactMap(\.imageFileName)

        if let storage {
            do {
                try storage.insertAtomically(records)
            } catch {
                for file in createdFiles {
                    ImageFileStorage.shared.delete(named: file)
                }
                errorMessage = "保存失败：\(error.localizedDescription)"
                throw error
            }
        }

        if let storage, let settings, settings.hasAPIKey {
            if analyzeInBackground {
                for record in records {
                    record.analysisJobState = .queued
                }
                storage.save()
                enqueueAnalysis(records: records, settings: settings, storage: storage)
            } else {
                _ = await analyze(records: records, settings: settings, storage: storage)
            }
        }

        if let storage, let settings {
            enqueueSourceTracing(records: records, settings: settings, storage: storage)
        }

        var result = CaptureSaveResult()
        result.savedCount = records.count
        result.invalidDraftIndexes = preparation.invalidDraftIndexes
        result.needsReviewIndexes = preparation.needsReviewIndexes
        savedResult = result
        updateDraftPersistenceAfterSave(savedRecordIDs: Set(records.map(\.id)))
        return result
    }

    private func updateDraftPersistenceAfterSave(savedRecordIDs: Set<UUID>) {
        guard draftPersistenceEnabled, let store = captureDraftStore else { return }
        draftAutosaveTask?.cancel()
        draftPersistenceEnabled = false
        let remaining = drafts.filter { !savedRecordIDs.contains($0.id) }
        guard !remaining.isEmpty else {
            store.clear()
            return
        }
        do {
            try store.save(makeCaptureSnapshot(
                drafts: remaining,
                step: .answer(index: 0)
            ))
            store.pruneImages(keeping: Set(remaining.map(\.id)))
        } catch {
            errorMessage = "未完成题目的草稿保存失败：\(error.localizedDescription)"
        }
    }

    // MARK: - 分步导航

    /// 兼容旧调用：现在导入后首先进入作答页，而不是题干编辑页。
    func beginVerification() {
        beginAnswering()
    }

    func beginAnswering(at index: Int = 0) {
        guard drafts.indices.contains(index) else { return }
        captureStep = .answer(index: index)
    }

    func addManualDraftAndBeginAnswering() {
        beginAnswering(at: addManualDraft())
    }

    func returnToImport() {
        captureStep = .importStep
    }

    func goToPreviousAnswer() {
        guard case .answer(let index) = captureStep else { return }
        if index > 0 {
            captureStep = .answer(index: index - 1)
        } else {
            captureStep = .importStep
        }
    }

    func goToNextAnswer() {
        guard case .answer(let index) = captureStep else { return }
        guard drafts.indices.contains(index) else { return }
        if index + 1 < drafts.count {
            captureStep = .answer(index: index + 1)
        } else {
            captureStep = .save
        }
    }

    func goToVerify(at index: Int) {
        guard drafts.indices.contains(index) else { return }
        captureStep = .verify(index: index)
    }

    func returnToAnswer(at index: Int) {
        guard drafts.indices.contains(index) else { return }
        captureStep = .answer(index: index)
    }

    func goToSaveStep() {
        captureStep = .save
    }

    #if DEBUG
    /// UI 测试夹具：注入 2 个有效 + 1 个无效草稿，跳过相册权限并进入作答页。
    func loadCaptureFixtureMixed() {
        drafts.removeAll()
        for index in 0..<2 {
            let draft = QuestionDraft(image: nil)
            draft.questionStem = "UI 测试有效题干 \(index)"
            draft.recognitionState = .recognized
            draft.correctAnswer = "A"
            draft.userAnswer = "B"
            observe(draft)
            drafts.append(draft)
        }
        let invalid = QuestionDraft(image: nil)
        invalid.recognitionState = .recognized
        observe(invalid)
        drafts.append(invalid)
        captureStep = .answer(index: 0)
    }
    #endif

    // MARK: - 后台分析队列

    private var jobQueue: AnalysisJobQueue?
    private var jobStorage: StorageService?
    private var didResumePendingJobs = false

    private func enqueueSourceTracing(
        records: [QuestionRecord],
        settings: AppSettings,
        storage: StorageService
    ) {
        for record in records where SourceTraceEngine.isCloze(
            stem: record.questionStem,
            options: record.options.map(\.text),
            aiSubtype: record.typeEnum == .yuyan ? .cloze : nil
        ) {
            Task {
                if featureFlags.sourceTraceV2 && !featureFlags.sourceTraceShadowMode {
                    guard let gateway = settings.makeSourceTraceGateway() else { return }
                    let coordinator = SourceTraceCoordinator(
                        traceRunner: { try await gateway.trace($0) },
                        featureFlags: featureFlags,
                        telemetry: { SourceTraceTelemetryStore.shared.record($0) }
                    )
                    _ = await coordinator.trace(record: record)
                    storage.save()
                    return
                }

                guard hasSearchConfiguration(settings) else {
                    record.applySourceTrace(SourceTraceResult(
                        status: .missingConfiguration,
                        evidence: "尚未配置百度搜索服务。",
                        checkedAt: .now
                    ))
                    storage.save()
                    if featureFlags.sourceTraceShadowMode,
                       let gateway = settings.makeSourceTraceGateway() {
                        let coordinator = SourceTraceCoordinator(
                            traceRunner: { try await gateway.trace($0) },
                            featureFlags: featureFlags,
                            telemetry: { SourceTraceTelemetryStore.shared.record($0) }
                        )
                        await coordinator.runShadow(on: record)
                    }
                    return
                }

                do {
                    let result = try await traceSource(
                        record.questionStem,
                        record.options.map(\.text),
                        record.typeEnum == .yuyan ? .cloze : nil,
                        record.correctOptionText,
                        settings
                    )
                    record.applySourceTrace(result)
                    storage.save()
                } catch {
                    record.applySourceTrace(SourceTraceResult(
                        status: .failed,
                        evidence: error.localizedDescription,
                        checkedAt: .now
                    ))
                    storage.save()
                }

                if featureFlags.sourceTraceShadowMode,
                   let gateway = settings.makeSourceTraceGateway() {
                    let coordinator = SourceTraceCoordinator(
                        traceRunner: { try await gateway.trace($0) },
                        featureFlags: featureFlags,
                        telemetry: { SourceTraceTelemetryStore.shared.record($0) }
                    )
                    await coordinator.runShadow(on: record)
                }
            }
        }
    }

    func enqueueAnalysis(records: [QuestionRecord], settings: AppSettings, storage: StorageService) {
        let queue = AnalysisJobQueue(maxConcurrentJobs: 3, worker: makeAnalysisWorker(settings: settings, storage: storage))
        let recordIDs = records.map(\.id)
        jobQueue = queue
        jobStorage = storage
        Task {
            await queue.enqueue(recordIDs: recordIDs)
        }
    }

    func cancelAnalysis(recordID: UUID) {
        guard let queue = jobQueue else { return }
        let storage = jobStorage
        Task {
            await queue.cancel(recordID: recordID)
            if let storage, let record = storage.record(id: recordID) {
                record.analysisJobState = .cancelled
                storage.save()
            }
        }
    }

    /// 下次启动恢复：queued / stale running 统一重新入队。
    func resumePendingJobs(storage: StorageService, settings: AppSettings) {
        guard !didResumePendingJobs, settings.hasAPIKey else { return }
        let pending = storage.fetchAll().filter {
            $0.analysisJobState == .queued || $0.analysisJobState == .running
        }
        for record in pending {
            record.analysisJobState = .queued
        }
        if !pending.isEmpty {
            guard storage.save() else { return }
            enqueueAnalysis(records: pending, settings: settings, storage: storage)
        }
        didResumePendingJobs = true
    }

    private func makeAnalysisWorker(settings: AppSettings, storage: StorageService) -> @Sendable (UUID) async -> Void {
        let mode = analysisMode
        let analyzeQuestion = analyzeQuestion
        let analyzeV2 = analyzeV2
        return { recordID in
            if mode == .legacy {
                await Self.runLegacyAnalysis(
                    recordID: recordID,
                    settings: settings,
                    storage: storage,
                    analyzeQuestion: analyzeQuestion
                )
                return
            }

            let input: AnalysisInput? = await MainActor.run {
                guard let record = storage.record(id: recordID) else { return nil }
                record.analysisJobState = .running
                storage.save()
                return QuestionDetailViewModel.makeInput(from: record)
            }
            guard let input else { return }

            if Task.isCancelled {
                await MainActor.run {
                    guard let record = storage.record(id: recordID) else { return }
                    record.analysisJobState = .cancelled
                    storage.save()
                }
                return
            }

            let outcome: AnalysisOutcome
            do {
                outcome = try await analyzeV2(input, settings)
            } catch {
                await MainActor.run {
                    guard let record = storage.record(id: recordID) else { return }
                    record.analysisJobState = Task.isCancelled ? .cancelled : .failed
                    storage.save()
                }
                return
            }

            await MainActor.run {
                guard let record = storage.record(id: recordID) else { return }
                guard !Task.isCancelled else {
                    record.analysisJobState = .cancelled
                    storage.save()
                    return
                }
                switch outcome {
                case .valid(let analysis, let metadata):
                    record.applyAnalysisV2(analysis, metadata: metadata)
                    record.analysisJobState = .succeeded
                case .degraded:
                    record.applyAnalysisOutcome(outcome)
                    record.analysisJobState = .degraded
                case .cancelled:
                    record.analysisJobState = .cancelled
                }
                storage.save()
            }
        }
    }

    private static func runLegacyAnalysis(
        recordID: UUID,
        settings: AppSettings,
        storage: StorageService,
        analyzeQuestion: AnalyzeQuestion
    ) async {
        guard let record = storage.record(id: recordID) else { return }
        record.analysisJobState = .running
        storage.save()

        guard !Task.isCancelled else {
            record.analysisJobState = .cancelled
            storage.save()
            return
        }

        do {
            let (result, raw) = try await analyzeQuestion(record, settings)
            guard !Task.isCancelled else {
                record.analysisJobState = .cancelled
                storage.save()
                return
            }
            record.apply(result, rawText: raw)
            record.analysisJobState = .succeeded
        } catch {
            record.analysisJobState = Task.isCancelled ? .cancelled : .failed
        }
        storage.save()
    }

    func analyze(
        records: [QuestionRecord],
        settings: AppSettings,
        storage: StorageService
    ) async -> BatchAnalysisSummary {
        isAnalyzing = true
        analysisProgress = 0
        var summary = BatchAnalysisSummary()
        defer { isAnalyzing = false }

        for record in records {
            do {
                switch analysisMode {
                case .v2:
                    let outcome = try await analyzeV2(
                        QuestionDetailViewModel.makeInput(from: record),
                        settings
                    )
                    switch outcome {
                    case .valid(let analysis, let metadata):
                        record.applyAnalysisV2(analysis, metadata: metadata)
                        summary.successCount += 1
                    case .degraded:
                        record.applyAnalysisOutcome(outcome)
                        summary.failureCount += 1
                    case .cancelled:
                        summary.failureCount += 1
                    }
                case .legacy:
                    let (result, raw) = try await analyzeQuestion(record, settings)
                    record.apply(result, rawText: raw)
                    summary.successCount += 1
                }
                storage.save()
            } catch {
                summary.failureCount += 1
            }
            analysisProgress += 1
        }
        if summary.failureCount > 0 {
            errorMessage = "有 \(summary.failureCount) 道题分析失败，可在详情页重试"
        }
        return summary
    }

}
