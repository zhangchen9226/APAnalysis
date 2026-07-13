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

    func delete(_ record: QuestionRecord) {
        context.delete(record)
        save()
    }

    func deleteAll() {
        let all = fetchAll()
        for record in all { context.delete(record) }
        save()
    }

    func save() {
        do {
            try context.save()
        } catch {
            print("⚠️ StorageService save error: \(error)")
        }
    }

    // MARK: - 查询
    func fetchAll() -> [QuestionRecord] {
        let descriptor = FetchDescriptor<QuestionRecord>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    func count() -> Int {
        (try? context.fetchCount(FetchDescriptor<QuestionRecord>())) ?? 0
    }
}
