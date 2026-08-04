import Foundation

/// 稳定错因排名的证据项。
struct WeaknessRank: Equatable {
    var errorCode: ErrorCategory
    var sampleCount: Int
    var lastOccurrence: Date?
    var dateRange: ClosedRange<Date>?
}

/// 基于稳定错因代码与样本量的弱项分析（不依赖自由文本）。
struct WeaknessAnalyzer {
    static let minimumSampleCount = 5

    func rank(
        records: [QuestionRecord],
        events: [StudyEventRecord]
    ) -> [WeaknessRank] {
        var groups: [ErrorCategory: (count: Int, first: Date?, last: Date?)] = [:]
        for record in records where record.masteryEnum != .mastered {
            guard record.analysisV2 != nil
                    || !record.errorType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            let category = stableErrorCategory(for: record)
            guard category != .other else { continue }
            var current = groups[category] ?? (count: 0, first: nil, last: nil)
            current.count += 1
            if current.first == nil || record.createdAt < (current.first ?? .distantFuture) {
                current.first = record.createdAt
            }
            if current.last == nil || record.createdAt > (current.last ?? .distantPast) {
                current.last = record.createdAt
            }
            groups[category] = current
        }
        return groups
            .filter { $0.value.count >= Self.minimumSampleCount }
            .map { category, stats in
                WeaknessRank(
                    errorCode: category,
                    sampleCount: stats.count,
                    lastOccurrence: stats.last,
                    dateRange: {
                        guard let first = stats.first, let last = stats.last else { return nil }
                        return first...last
                    }()
                )
            }
            .sorted { $0.sampleCount > $1.sampleCount }
    }

    private func stableErrorCategory(for record: QuestionRecord) -> ErrorCategory {
        if let v2 = record.analysisV2 {
            return v2.diagnosis.errorCode
        }
        return ErrorCategory.normalize(record.errorType)
    }
}
