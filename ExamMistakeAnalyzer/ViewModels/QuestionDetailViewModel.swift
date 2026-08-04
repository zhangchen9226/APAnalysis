import Foundation
import Combine

/// 分析生成状态机：核心先行，详情按需加载。
enum AnalysisGenerationState: Equatable {
    case idle
    case loadingCore
    case coreReady
    case loadingDetails
    case complete
    case degraded
    case cancelled
}

/// 首屏分层展示的区块（顺序即视觉与无障碍顺序）。
enum AnalysisSection: String, CaseIterable, Hashable {
    case diagnosis
    case evidence
    case action
    case contrast
    case solution
    case knowledge
    case otherOptions
    case trap
}

/// 错题详情页：V1 能力保留，V2 核心分析先于详情可见。
@MainActor
final class QuestionDetailViewModel: ObservableObject {
    @Published var isAnalyzing = false
    @Published var isTracingSource = false
    @Published var errorMessage: String?
    @Published var analysisState: AnalysisGenerationState = .idle
    @Published private(set) var currentAnalysis: AIAnalysisV2?
    @Published private(set) var expandedSections: Set<String> = []
    @Published var sourceTraceV2State: SourceTraceCoordinator.PresentationState = .idle

    typealias HasSearchConfiguration = (AppSettings) -> Bool
    typealias TraceSource = (String, [String], QuestionSubtype?, AppSettings) async throws -> SourceTraceResult

    private let hasSearchConfiguration: HasSearchConfiguration
    private let traceSource: TraceSource
    private var injectedAnalysisService: AnalysisService?
    private var lazyAnalysisService: AnalysisService?
    private var injectedSourceTraceCoordinator: SourceTraceCoordinator?
    private var lazySourceTraceCoordinator: SourceTraceCoordinator?

    init(
        analysisService: AnalysisService? = nil,
        sourceTraceCoordinator: SourceTraceCoordinator? = nil,
        initialAnalysis: AIAnalysisV2? = nil,
        initialAnalysisState: AnalysisGenerationState = .idle,
        hasSearchConfiguration: @escaping HasSearchConfiguration = { $0.hasBaiduSearchAPIKey },
        traceSource: @escaping TraceSource = { stem, options, subtype, settings in
            try await settings.makeSourceTracingService().trace(
                stem: stem,
                options: options,
                aiSubtype: subtype
            )
        }
    ) {
        self.injectedAnalysisService = analysisService
        self.injectedSourceTraceCoordinator = sourceTraceCoordinator
        self.hasSearchConfiguration = hasSearchConfiguration
        self.traceSource = traceSource
        self.currentAnalysis = initialAnalysis
        self.analysisState = initialAnalysisState
    }

    // MARK: - V2 分析（核心先行）

    func reanalyze(record: QuestionRecord, storage: StorageService? = nil, settings: AppSettings? = nil) async {
        guard let service = analysisService(for: settings) else {
            errorMessage = "尚未配置 DeepSeek API Key，请前往设置页填写。"
            analysisState = .degraded
            return
        }
        analysisState = .loadingCore
        errorMessage = nil
        isAnalyzing = true
        defer { isAnalyzing = false }
        do {
            let outcome = try await service.analyze(input: Self.makeInput(from: record))
            if Task.isCancelled {
                analysisState = .cancelled
                return
            }
            apply(outcome, to: record, storage: storage)
        } catch {
            // 传输错误保留旧的有效结果
            analysisState = record.analysisV2 != nil ? .coreReady : .degraded
            errorMessage = error.localizedDescription
        }
    }

    /// 仅在用户展开缺失区块时请求详情；取消/失败回到 coreReady。
    func loadDetails(record: QuestionRecord, storage: StorageService? = nil, settings: AppSettings? = nil) async {
        guard let core = currentAnalysis ?? record.analysisV2,
              let service = analysisService(for: settings) else {
            return
        }
        analysisState = .loadingDetails
        errorMessage = nil
        do {
            let outcome = try await service.loadDetails(input: Self.makeInput(from: record), core: core)
            if Task.isCancelled {
                analysisState = .coreReady
                return
            }
            switch outcome {
            case .valid(let merged, let metadata):
                currentAnalysis = merged
                record.applyAnalysisV2(merged, metadata: metadata)
                storage?.save()
                analysisState = .complete
            case .degraded(let errors, _):
                analysisState = .coreReady
                errorMessage = "详情生成失败：\(errors.map(\.persistenceCode).joined(separator: "、"))"
            case .cancelled:
                analysisState = .coreReady
            }
        } catch {
            analysisState = .coreReady
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - 首屏分层

    var visibleSections: [AnalysisSection] {
        let core = [AnalysisSection.diagnosis, .evidence, .action, .contrast]
        switch analysisState {
        case .idle, .loadingCore, .cancelled:
            return []
        case .coreReady, .loadingDetails, .degraded:
            return core.filter { hasContent($0) }
        case .complete:
            return (core + [.solution, .knowledge, .otherOptions, .trap])
                .filter { hasContent($0) }
        }
    }

    func hasContent(_ section: AnalysisSection) -> Bool {
        guard let analysis = currentAnalysis else { return false }
        switch section {
        case .diagnosis:
            return !analysis.diagnosis.headline.whitespaceTrimmed.isEmpty
        case .evidence:
            return !analysis.diagnosis.evidence.isEmpty
        case .action:
            return analysis.actions.contains { !$0.action.whitespaceTrimmed.isEmpty }
        case .contrast:
            return !analysis.contrast.decisiveDifference.whitespaceTrimmed.isEmpty
        case .solution:
            return !analysis.solution.key.whitespaceTrimmed.isEmpty || !analysis.solution.steps.isEmpty
        case .knowledge:
            return !analysis.knowledgeTags.isEmpty
        case .otherOptions:
            return !analysis.optionNotes.isEmpty
        case .trap:
            return !analysis.trap.whitespaceTrimmed.isEmpty
        }
    }

    func isExpanded(_ section: AnalysisSection) -> Bool {
        expandedSections.contains(section.rawValue)
    }

    /// 展开/收起；在 coreReady 时展开未加载区块会触发详情请求。
    func toggle(
        _ section: AnalysisSection,
        record: QuestionRecord? = nil,
        storage: StorageService? = nil,
        settings: AppSettings? = nil
    ) {
        if expandedSections.contains(section.rawValue) {
            expandedSections.remove(section.rawValue)
        } else {
            expandedSections.insert(section.rawValue)
            if analysisState == .coreReady, let record {
                Task {
                    await loadDetails(record: record, storage: storage, settings: settings)
                }
            }
        }
    }

    // MARK: - V1 能力（保留）

    /// 重新进行 AI 分析（V1 路径）。
    func reanalyze(record: QuestionRecord, settings: AppSettings, storage: StorageService) async {
        guard settings.hasAPIKey else {
            errorMessage = DeepSeekError.missingAPIKey.errorDescription
            return
        }
        isAnalyzing = true
        errorMessage = nil
        defer { isAnalyzing = false }
        do {
            let service = settings.makeDeepSeekService()
            let (result, raw) = try await service.analyzeQuestion(record: record)
            record.apply(result, rawText: raw)
            storage.save()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func retrace(record: QuestionRecord, settings: AppSettings, storage: StorageService) async {
        guard hasSearchConfiguration(settings) else {
            errorMessage = BaiduWebSearchError.missingAPIKey.errorDescription
            return
        }
        let options = record.options.map(\.text)
        let subtype: QuestionSubtype? = record.typeEnum == .yuyan ? .cloze : nil
        guard SourceTraceEngine.isCloze(
            stem: record.questionStem,
            options: options,
            aiSubtype: subtype
        ) else {
            errorMessage = "仅选词填空题支持文章来源溯源。"
            return
        }

        isTracingSource = true
        errorMessage = nil
        defer { isTracingSource = false }
        do {
            let result = try await traceSource(record.questionStem, options, subtype, settings)
            record.applySourceTrace(result)
            storage.save()
        } catch {
            // 搜索或 AI 核验错误都保留已有结果，避免临时故障覆盖之前的溯源证据。
            errorMessage = error.localizedDescription
        }
    }

    /// V2 溯源：非阻塞展示状态；技术失败保留旧结果。
    func traceV2(record: QuestionRecord, settings: AppSettings?, storage: StorageService) async {
        guard let coordinator = sourceTraceCoordinator(for: settings) else {
            sourceTraceV2State = .missingConfiguration
            errorMessage = "尚未配置来源溯源服务（地址 + 令牌）。"
            return
        }
        sourceTraceV2State = .tracing
        errorMessage = nil
        let state = await coordinator.trace(record: record)
        sourceTraceV2State = state
        storage.save()
    }

    func shouldOfferSourceTrace(for record: QuestionRecord) -> Bool {
        if record.typeEnum == .yuyan { return true }
        if ![SourceTraceStatus.pending, .notApplicable].contains(record.sourceTraceResult.status) {
            return true
        }
        return SourceTraceEngine.isCloze(
            stem: record.questionStem,
            options: record.options.map(\.text),
            aiSubtype: nil
        )
    }

    func setMastery(_ status: MasteryStatus, record: QuestionRecord, storage: StorageService) {
        record.masteryEnum = status
        record.updatedAt = .now
        // 切换状态时同步刷新下次复盘时间
        record.nextReviewAt = DateReviewScheduler.nextReviewDate(for: status)
        storage.save()
    }

    func delete(record: QuestionRecord, storage: StorageService) {
        storage.delete(record)
    }

    // MARK: - 私有

    private func apply(_ outcome: AnalysisOutcome, to record: QuestionRecord, storage: StorageService?) {
        switch outcome {
        case .valid(let analysis, let metadata):
            currentAnalysis = analysis
            record.applyAnalysisV2(analysis, metadata: metadata)
            storage?.save()
            analysisState = .coreReady
        case .degraded(let errors, _):
            record.applyAnalysisOutcome(outcome)
            storage?.save()
            analysisState = .degraded
            errorMessage = "分析未通过校验：\(errors.map(\.persistenceCode).joined(separator: "、"))"
        case .cancelled:
            analysisState = .cancelled
        }
    }

    private func analysisService(for settings: AppSettings?) -> AnalysisService? {
        if let injected = injectedAnalysisService { return injected }
        guard let settings else { return nil }
        let service = AnalysisService(client: settings.makeDeepSeekService())
        lazyAnalysisService = service
        return service
    }

    private func sourceTraceCoordinator(for settings: AppSettings?) -> SourceTraceCoordinator? {
        if let injected = injectedSourceTraceCoordinator { return injected }
        guard let settings, let gateway = settings.makeSourceTraceGateway() else { return nil }
        let coordinator = SourceTraceCoordinator(traceRunner: { try await gateway.trace($0) })
        lazySourceTraceCoordinator = coordinator
        return coordinator
    }

    static func makeInput(from record: QuestionRecord) -> AnalysisInput {
        AnalysisInput(
            questionType: record.typeEnum,
            stem: record.questionStem.isEmpty ? record.ocrRawText : record.questionStem,
            options: record.options.map(\.text),
            correctAnswer: record.correctAnswer,
            userAnswer: record.userAnswer,
            userReason: record.userReason,
            difficulty: record.difficulty
        )
    }
}
