import Foundation
import Combine

/// 错题详情页的操作：重新分析、状态切换、删除。
@MainActor
final class QuestionDetailViewModel: ObservableObject {
    @Published var isAnalyzing = false
    @Published var errorMessage: String?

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
