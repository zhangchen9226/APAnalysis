import Foundation
import Combine

/// 错题详情页的操作：重新分析、状态切换、删除。
@MainActor
final class QuestionDetailViewModel: ObservableObject {
    @Published var isAnalyzing = false
    @Published var isTracingSource = false
    @Published var errorMessage: String?

    typealias HasSearchConfiguration = (AppSettings) -> Bool
    typealias TraceSource = (String, [String], QuestionSubtype?, AppSettings) async throws -> SourceTraceResult

    private let hasSearchConfiguration: HasSearchConfiguration
    private let traceSource: TraceSource

    init(
        hasSearchConfiguration: @escaping HasSearchConfiguration = { $0.hasBaiduSearchAPIKey },
        traceSource: @escaping TraceSource = { stem, options, subtype, settings in
            try await settings.makeSourceTracingService().trace(
                stem: stem,
                options: options,
                aiSubtype: subtype
            )
        }
    ) {
        self.hasSearchConfiguration = hasSearchConfiguration
        self.traceSource = traceSource
    }

    /// 重新进行 AI 分析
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
}
