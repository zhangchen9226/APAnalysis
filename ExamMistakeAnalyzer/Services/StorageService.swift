import Foundation
import SwiftData

/// 封装 SwiftData 的常用 CRUD / 查询操作，供 ViewModel 调用。
/// 视图层也可以直接使用 @Query，但跨视图的统计/复盘/批量操作走这里更清晰。
@MainActor
final class StorageService {
    let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    // MARK: - 写入
    func insert(_ record: QuestionRecord) {
        context.insert(record)
        save()
    }

    func insert(_ records: [QuestionRecord]) {
        records.forEach(context.insert)
        save()
    }

    /// 原子插入：保存失败时回滚，不留下部分记录。
    func insertAtomically(_ records: [QuestionRecord]) throws {
        for record in records {
            context.insert(record)
        }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    func delete(_ record: QuestionRecord) {
        context.delete(record)
        save()
    }

    func deleteAll() {
        let all = fetchAll()
        for record in all { context.delete(record) }
        save()
    }

    func deleteAllData() throws {
        let questions = try context.fetch(FetchDescriptor<QuestionRecord>())
        let imageFiles = questions.compactMap(\.imageFileName)
        for record in questions {
            context.delete(record)
        }
        for record in try context.fetch(FetchDescriptor<ShenlunArticleAnalysisRecord>()) { context.delete(record) }
        for record in try context.fetch(FetchDescriptor<ShenlunMaterialRecord>()) { context.delete(record) }
        for record in try context.fetch(FetchDescriptor<ShenlunPracticeRecord>()) { context.delete(record) }
        for record in try context.fetch(FetchDescriptor<StudyEventRecord>()) { context.delete(record) }
        for record in try context.fetch(FetchDescriptor<ExamPaperReview>()) { context.delete(record) }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        imageFiles.forEach { _ = ImageFileStorage.shared.delete(named: $0) }
        let defaults = UserDefaults.standard
        [
            "shenlun_analyzed_article_urls",
            "shenlun_material_analysis",
            "shenlun_v2_migration_completed",
            "political_theory_completed_items",
            "study_card_next_review_dates",
            "source_trace_shadow_metrics_v1",
        ].forEach { defaults.removeObject(forKey: $0) }
        NotificationCenter.default.post(name: .learningDataDidChange, object: nil)
    }

    @discardableResult
    func save() -> Bool {
        do {
            try context.save()
            return true
        } catch {
            context.rollback()
            print("⚠️ StorageService save error: \(error)")
            return false
        }
    }

    // MARK: - 查询
    func fetchAll() -> [QuestionRecord] {
        let descriptor = FetchDescriptor<QuestionRecord>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    /// 按 ID 重新加载记录（后台任务必须用 ID 重载，避免持有过期上下文对象）。
    func record(id: UUID) -> QuestionRecord? {
        let descriptor = FetchDescriptor<QuestionRecord>(
            predicate: #Predicate { $0.id == id }
        )
        return (try? context.fetch(descriptor))?.first
    }

    func count() -> Int {
        (try? context.fetchCount(FetchDescriptor<QuestionRecord>())) ?? 0
    }
}

extension Notification.Name {
    static let learningDataDidChange = Notification.Name("APAnalysis.LearningDataDidChange")
}
