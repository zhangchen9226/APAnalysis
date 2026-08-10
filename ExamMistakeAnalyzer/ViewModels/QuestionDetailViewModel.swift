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

/// 错题详情页：按组合根开关在 V1 / V2 之间切换；默认关 V2 时走遗留路径。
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
    typealias TraceSource = (String, [String], QuestionSubtype?, String?, AppSettings) async throws -> SourceTraceResult
    typealias LegacyAnalyzer = @MainActor (QuestionRecord, AppSettings) async throws -> (AIAnalysisResult, String)

    private let hasSearchConfiguration: HasSearchConfiguration
    private let traceSource: TraceSource
    private let legacyAnalyzer: LegacyAnalyzer

    private var analysisMode: AppComposition.AnalysisMode = .legacy
    private var featureFlags = FeatureFlags()
    private var injectedAnalysisService: AnalysisService?
    private var lazyAnalysisService: AnalysisService?
    private var injectedSourceTraceCoordinator: SourceTraceCoordinator?
    private var lazySourceTraceCoordinator: SourceTraceCoordinator?
    private var didConfigureFromComposition = false

    init(
        analysisService: AnalysisService? = nil,
        sourceTraceCoordinator: SourceTraceCoordinator? = nil,
        initialAnalysis: AIAnalysisV2? = nil,
        initialAnalysisState: AnalysisGenerationState = .idle,
        analysisMode: AppComposition.AnalysisMode = .legacy,
        featureFlags: FeatureFlags = FeatureFlags(),
        hasSearchConfiguration: @escaping HasSearchConfiguration = { $0.hasBaiduSearchAPIKey },
        traceSource: @escaping TraceSource = { stem, options, subtype, correctOption, settings in
            try await settings.makeSourceTracingService().trace(
                stem: stem,
                options: options,
                aiSubtype: subtype,
                correctOption: correctOption
            )
        },
        legacyAnalyzer: @escaping LegacyAnalyzer = { record, settings in
            try await settings.makeDeepSeekService().analyzeQuestion(record: record)
        }
    ) {
        self.injectedAnalysisService = analysisService
        self.injectedSourceTraceCoordinator = sourceTraceCoordinator
        self.hasSearchConfiguration = hasSearchConfiguration
        self.traceSource = traceSource
        self.legacyAnalyzer = legacyAnalyzer
        // 显式注入 AnalysisService 时视为 V2（测试夹具与组合根）；否则尊重 analysisMode 参数。
        self.analysisMode = analysisService != nil ? .v2 : analysisMode
        self.featureFlags = featureFlags
        self.currentAnalysis = initialAnalysis
        self.analysisState = initialAnalysisState
    }

    /// 从组合根注入模式与依赖；详情页 onAppear 调用，禁止子系统散读 UserDefaults。
    func configure(from composition: AppComposition) {
        guard !didConfigureFromComposition else { return }
        didConfigureFromComposition = true
        analysisMode = composition.analysisMode
        featureFlags = composition.flags
        // 正式请求按调用时传入的 AppSettings 构造，确保用户刚更新的 Key/URL 立即生效。
        // 显式 init 注入仅保留给测试夹具，不从组合根缓存网络客户端。
    }

    // MARK: - 统一重新分析入口

    /// UI 统一入口：按功能开关分发 V1 / V2。
    func reanalyze(record: QuestionRecord, storage: StorageService? = nil, settings: AppSettings? = nil) async {
        switch analysisMode {
        case .v2:
            await reanalyzeV2(record: record, storage: storage, settings: settings)
        case .legacy:
            guard let settings, let storage else {
                errorMessage = "缺少分析配置"
                return
            }
            await reanalyzeLegacy(record: record, settings: settings, storage: storage)
        }
    }

    // MARK: - V2 分析（核心先行）

    private func reanalyzeV2(record: QuestionRecord, storage: StorageService?, settings: AppSettings?) async {
        // 注入了 AnalysisService 时允许无 settings（单元测试）；真实路径仍校验 Key。
        if injectedAnalysisService == nil {
            guard let settings, settings.hasAPIKey else {
                errorMessage = "尚未配置 DeepSeek API Key，请前往设置页填写。"
                analysisState = .degraded
                return
            }
        }
        guard let service = analysisService(for: settings) else {
            errorMessage = "分析服务不可用。"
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
        guard analysisMode == .v2 else { return }
        guard let core = currentAnalysis ?? record.analysisV2,
              let settings,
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
                if storage?.save() == false {
                    analysisState = .coreReady
                    errorMessage = "完整分析保存失败，请重试。"
                } else {
                    analysisState = .complete
                }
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
            if analysisMode == .v2,
               analysisState == .coreReady,
               !hasContent(section),
               let record {
                Task {
                    await loadDetails(record: record, storage: storage, settings: settings)
                }
            }
        }
    }

    // MARK: - V1 能力（保留）

    /// 重新进行 AI 分析（V1 路径）。
    func reanalyzeLegacy(record: QuestionRecord, settings: AppSettings, storage: StorageService) async {
        guard settings.hasAPIKey else {
            errorMessage = DeepSeekError.missingAPIKey.errorDescription
            return
        }
        isAnalyzing = true
        errorMessage = nil
        defer { isAnalyzing = false }
        do {
            let (result, raw) = try await legacyAnalyzer(record, settings)
            record.apply(result, rawText: raw)
            guard storage.save() else {
                errorMessage = "分析结果保存失败，请重试。"
                return
            }
            // 若有 V2 投影可读则同步首屏状态
            if let v2 = record.analysisV2 {
                currentAnalysis = v2
                analysisState = .coreReady
            } else {
                currentAnalysis = record.legacyAnalysisProjection
                analysisState = .complete
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 兼容旧调用签名：等价于 legacy 路径（仅当外部仍传全参数时）。
    func reanalyze(record: QuestionRecord, settings: AppSettings, storage: StorageService) async {
        await reanalyze(record: record, storage: storage, settings: settings)
    }

    func retrace(record: QuestionRecord, settings: AppSettings, storage: StorageService) async {
        // V2 开且非影子：走证据后端；否则走遗留选词填空路径
        if featureFlags.sourceTraceV2, !featureFlags.sourceTraceShadowMode {
            await traceV2(record: record, settings: settings, storage: storage)
            return
        }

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
            let result = try await traceSource(
                record.questionStem,
                options,
                subtype,
                record.correctOptionText,
                settings
            )
            record.applySourceTrace(result)
            guard storage.save() else {
                errorMessage = "溯源结果保存失败，请重试。"
                return
            }
            // 影子模式：V2 并行不写覆盖结果
            if featureFlags.sourceTraceShadowMode {
                Task {
                    await sourceTraceCoordinator(for: settings)?.runShadow(on: record)
                }
            }
        } catch {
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
        if state == .evidenceReady, !storage.save() {
            sourceTraceV2State = .technicalFailure
            errorMessage = "溯源证据保存失败，请重试。"
        }
    }

    func shouldOfferSourceTrace(for record: QuestionRecord) -> Bool {
        if record.typeEnum == .yuyan { return true }
        if ![SourceTraceStatus.pending, .notApplicable].contains(record.sourceTraceResult.status) {
            return true
        }
        if record.sourceTraceV2Artifact != nil { return true }
        return SourceTraceEngine.isCloze(
            stem: record.questionStem,
            options: record.options.map(\.text),
            aiSubtype: nil
        )
    }

    /// 掌握状态变更统一走 AdaptiveReview 间隔（3/7/15/30/60），消除 DateReview 双轨。
    func setMastery(_ status: MasteryStatus, record: QuestionRecord, storage: StorageService) {
        let now = Date()
        let outcome: AdaptiveReviewOutcome
        switch status {
        case .notReviewed:
            outcome = .stillConfused
        case .needsWork:
            outcome = .partial
        case .mastered:
            outcome = .mastered
        }
        let transition = AdaptiveReviewScheduler.transition(
            stage: record.reviewStage,
            lapses: record.reviewLapseCount,
            outcome: outcome,
            now: now
        )
        record.masteryEnum = status
        record.reviewStage = transition.newStage
        record.reviewLapseCount = transition.newLapseCount
        record.nextReviewAt = transition.nextReviewAt
        record.updatedAt = now
        if !storage.save() {
            errorMessage = "复盘状态保存失败，请重试。"
        }
    }

    func delete(record: QuestionRecord, storage: StorageService) {
        storage.delete(record)
    }

    func hydrateFromRecord(_ record: QuestionRecord) {
        if let v2 = record.analysisV2 {
            currentAnalysis = v2
            analysisState = .coreReady
        } else if record.hasAIAnalysis {
            currentAnalysis = record.legacyAnalysisProjection
            analysisState = .complete
        }
    }

    // MARK: - 私有

    private func apply(_ outcome: AnalysisOutcome, to record: QuestionRecord, storage: StorageService?) {
        switch outcome {
        case .valid(let analysis, let metadata):
            currentAnalysis = analysis
            record.applyAnalysisV2(analysis, metadata: metadata)
            if storage?.save() == false {
                analysisState = .degraded
                errorMessage = "分析结果保存失败，请重试。"
            } else {
                analysisState = .coreReady
            }
        case .degraded(let errors, _):
            record.applyAnalysisOutcome(outcome)
            _ = storage?.save()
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
        let coordinator = SourceTraceCoordinator(
            traceRunner: { try await gateway.trace($0) },
            featureFlags: featureFlags,
            telemetry: { SourceTraceTelemetryStore.shared.record($0) }
        )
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
