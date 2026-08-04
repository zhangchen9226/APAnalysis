import Foundation
import SwiftData

/// 学习事件存取（按时间与来源查询）。
@MainActor
final class StudyEventStore {
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    func insert(_ event: StudyEventRecord) {
        context.insert(event)
    }

    func record(_ event: StudyEventRecord) throws {
        context.insert(event)
        try context.save()
    }

    func events(since date: Date) throws -> [StudyEventRecord] {
        let descriptor = FetchDescriptor<StudyEventRecord>(
            predicate: #Predicate { $0.occurredAt >= date },
            sortBy: [SortDescriptor(\.occurredAt)]
        )
        return try context.fetch(descriptor)
    }

    func events(for sourceID: String) throws -> [StudyEventRecord] {
        let descriptor = FetchDescriptor<StudyEventRecord>(
            predicate: #Predicate { $0.sourceID == sourceID }
        )
        return try context.fetch(descriptor)
    }
}
