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
    let id = UUID()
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

    init(image: PlatformImage? = nil) {
        self.image = image
    }

    var hasQuestionStem: Bool {
        !questionStem.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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

/// 添加错题页面的状态机：图片 -> OCR -> 解析 -> 编辑 -> 保存 ->（可选）AI 分析。
@MainActor
final class AddQuestionViewModel: ObservableObject {

    typealias RecognizeText = (PlatformImage) async throws -> String
    typealias StructureQuestion = (String, AppSettings) async throws -> VisionOCRResult
    typealias AnalyzeQuestion = (QuestionRecord, AppSettings) async throws -> (AIAnalysisResult, String)
    typealias HasSearchConfiguration = (AppSettings) -> Bool
    typealias TraceSource = (String, [String], QuestionSubtype?, AppSettings) async throws -> SourceTraceResult

    @Published var drafts: [QuestionDraft] = []
    @Published var captureStep: CaptureStep = .importStep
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
    private let hasSearchConfiguration: HasSearchConfiguration
    private let traceSource: TraceSource
    private var draftSubscriptions: [UUID: AnyCancellable] = [:]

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
        traceSource: @escaping TraceSource = { stem, options, subtype, settings in
            try await settings.makeSourceTracingService().trace(
                stem: stem,
                options: options,
                aiSubtype: subtype
            )
        },
        analyzeQuestion: @escaping AnalyzeQuestion = { record, settings in
            try await settings.makeDeepSeekService().analyzeQuestion(record: record)
        },
        analysisMode: AppComposition.AnalysisMode = .legacy,
        featureFlags: FeatureFlags = FeatureFlags()
    ) {
        self.recognizeText = recognizeText
        self.structureQuestion = structureQuestion
        self.hasSearchConfiguration = hasSearchConfiguration
        self.traceSource = traceSource
        self.analyzeQuestion = analyzeQuestion
        self.analysisMode = analysisMode
        self.featureFlags = featureFlags
    }

    /// 从组合根同步分析/溯源模式。
    func configure(from composition: AppComposition) {
        analysisMode = composition.analysisMode
        featureFlags = composition.flags
    }

    func addImages(_ images: [PlatformImage]) {
        let additions = images.map(QuestionDraft.init)
        for draft in additions {
            draftSubscriptions[draft.id] = draft.objectWillChange.sink { [weak self] _ in
                self?.objectWillChange.send()
            }
        }
        drafts.append(contentsOf: additions)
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

    // MARK: - 三步录题状态机

    /// 只把有效题放入保存清单；无效/待处理草稿不阻塞其余题。
    func prepareSave(persistImages: Bool = false) -> SavePreparation {
        var result = SavePreparation()
        for (index, draft) in drafts.enumerated() {
            switch draft.validity {
            case .valid:
                result.validRecords.append(draft.buildRecord(persistImage: persistImages))
            case .needsReview(let reason):
                result.needsReviewIndexes.append(index)
            case .invalid(let reason):
                result.invalidDraftIndexes.append(index)
            }
        }
        return result
    }

    /// 原子保存有效题（不需要 API Key）；失败时回滚并清理孤儿图片文件。
    func saveValidDrafts(
        analyzeAfterSave: Bool,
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

        if analyzeAfterSave, let storage, let settings, settings.hasAPIKey {
            switch analysisMode {
            case .v2:
                for record in records {
                    record.analysisJobState = .queued
                }
                storage.save()
                enqueueAnalysis(records: records, settings: settings, storage: storage)
            case .legacy:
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
        return result
    }

    // MARK: - 三步导航

    func beginVerification() {
        guard !drafts.isEmpty else { return }
        captureStep = .verify(index: 0)
    }

    func goToPreviousDraft() {
        if case .verify(let index) = captureStep, index > 0 {
            captureStep = .verify(index: index - 1)
        } else {
            captureStep = .importStep
        }
    }

    func goToNextDraft() {
        if case .verify(let index) = captureStep {
            if index + 1 < drafts.count {
                captureStep = .verify(index: index + 1)
            } else {
                captureStep = .save
            }
        }
    }

    func goToVerify(at index: Int) {
        guard drafts.indices.contains(index) else { return }
        captureStep = .verify(index: index)
    }

    func goToSaveStep() {
        captureStep = .save
    }

    #if DEBUG
    /// UI 测试夹具：注入 2 个有效 + 1 个无效草稿，跳过相册权限并直接进入校对页。
    func loadCaptureFixtureMixed() {
        drafts.removeAll()
        for index in 0..<2 {
            let draft = QuestionDraft(image: nil)
            draft.questionStem = "UI 测试有效题干 \(index)"
            draft.recognitionState = .recognized
            drafts.append(draft)
        }
        let invalid = QuestionDraft(image: nil)
        invalid.recognitionState = .recognized
        drafts.append(invalid)
        captureStep = .verify(index: 0)
    }
    #endif

    // MARK: - 后台分析队列

    private var jobQueue: AnalysisJobQueue?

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
        jobQueue = queue
        Task {
            await queue.enqueue(recordIDs: records.map(\.id))
        }
    }

    func cancelAnalysis(recordID: UUID) {
        guard let queue = jobQueue else { return }
        Task {
            await queue.cancel(recordID: recordID)
        }
    }

    /// 下次启动恢复：stale running → queued，并重新入队。
    func resumePendingJobs(storage: StorageService, settings: AppSettings) {
        let stale = storage.fetchAll().filter { $0.analysisJobState == .running }
        for record in stale {
            record.analysisJobState = .queued
        }
        if !stale.isEmpty {
            storage.save()
            enqueueAnalysis(records: stale, settings: settings, storage: storage)
        }
    }

    private func makeAnalysisWorker(settings: AppSettings, storage: StorageService) -> @Sendable (UUID) async -> Void {
        let mode = analysisMode
        return { recordID in
            if mode == .legacy {
                do {
                    let recordOpt = await MainActor.run { () -> QuestionRecord? in
                        guard let record = storage.record(id: recordID) else { return nil }
                        record.analysisJobState = .running
                        storage.save()
                        return record
                    }
                    guard let record = recordOpt else { return }
                    if Task.isCancelled {
                        await MainActor.run {
                            record.analysisJobState = .cancelled
                            storage.save()
                        }
                        return
                    }
                    let (result, raw) = try await settings.makeDeepSeekService().analyzeQuestion(record: record)
                    await MainActor.run {
                        record.apply(result, rawText: raw)
                        record.analysisJobState = .succeeded
                        storage.save()
                    }
                } catch {
                    await MainActor.run {
                        if let record = storage.record(id: recordID) {
                            record.analysisJobState = .failed
                            storage.save()
                        }
                    }
                }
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

            let service = AnalysisService(client: settings.makeDeepSeekService())
            let outcome: AnalysisOutcome
            do {
                outcome = try await service.analyze(input: input)
            } catch {
                await MainActor.run {
                    guard let record = storage.record(id: recordID) else { return }
                    record.analysisJobState = .failed
                    storage.save()
                }
                return
            }

            await MainActor.run {
                guard let record = storage.record(id: recordID) else { return }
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
                    let service = AnalysisService(client: settings.makeDeepSeekService())
                    let outcome = try await service.analyze(input: QuestionDetailViewModel.makeInput(from: record))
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
