import Foundation

struct StatisticsData {
    var typeCounts: [(type: QuestionType, count: Int)] = []
    var topErrorTypes: [(name: String, count: Int)] = []
    var topThinkingBugs: [(name: String, count: Int)] = []
    var topTags: [(name: String, count: Int)] = []
    var trend30Days: [(date: Date, count: Int)] = []
    var masteryRate: Double = 0          // 已掌握 / 总数
    var needsWorkCount: Int = 0
    var total: Int = 0
    var errorAggregates: [ErrorAggregate] = []

    struct ErrorAggregate: Equatable {
        var category: ErrorCategory
        var count: Int
        var lastOccurrence: Date?
        var recurrenceRate30Days: Double
    }
}

/// 统计分析页的数据计算。纯函数式。
struct StatisticsViewModel {

    func compute(from records: [QuestionRecord], now: Date = .now) -> StatisticsData {
        var data = StatisticsData()
        let calendar = Calendar.current
        data.total = records.count

        data.typeCounts = QuestionType.allCases.map { type in
            (type, records.filter { $0.typeEnum == type }.count)
        }.filter { $0.1 > 0 }

        // 稳定聚合：V2 用稳定枚举，V1 归一化到稳定错因，绝不使用整段诊断文本做 key
        data.topErrorTypes = frequency(records.map { stableErrorCategory(for: $0).rawValue })
        data.topThinkingBugs = frequency(records.map { stableThinkingCode(for: $0).rawValue })
        data.topTags = frequency(records.flatMap { stableTags(for: $0) })

        let mastered = records.filter { $0.masteryEnum == .mastered }.count
        data.masteryRate = records.isEmpty ? 0 : Double(mastered) / Double(records.count)
        data.needsWorkCount = records.filter { $0.masteryEnum == .needsWork }.count

        // 最近 30 天趋势
        var trend: [(Date, Int)] = []
        for offset in (0..<30).reversed() {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: now) else { continue }
            let count = records.filter { calendar.isDate($0.createdAt, inSameDayAs: day) }.count
            trend.append((calendar.startOfDay(for: day), count))
        }
        data.trend30Days = trend

        // 稳定错因聚合：重复次数、最后发生时间、30 天复发率
        let dayStart = calendar.startOfDay(for: now)
        let thirtyDaysAgo = calendar.date(byAdding: .day, value: -30, to: dayStart) ?? dayStart
        var aggregateMap: [ErrorCategory: (count: Int, last: Date?)] = [:]
        for record in records {
            let category = stableErrorCategory(for: record)
            var current = aggregateMap[category] ?? (count: 0, last: nil)
            current.count += 1
            if current.last == nil || record.createdAt > (current.last ?? .distantPast) {
                current.last = record.createdAt
            }
            aggregateMap[category] = current
        }
        data.errorAggregates = aggregateMap
            .map { category, stats in
                let inLast30 = records.filter {
                    stableErrorCategory(for: $0) == category && $0.createdAt >= thirtyDaysAgo
                }.count
                let rate = stats.count == 0 ? 0 : Double(inLast30) / Double(stats.count)
                return StatisticsData.ErrorAggregate(
                    category: category,
                    count: stats.count,
                    lastOccurrence: stats.last,
                    recurrenceRate30Days: rate
                )
            }
            .sorted { $0.count > $1.count }

        return data
    }

    private func stableErrorCategory(for record: QuestionRecord) -> ErrorCategory {
        if let v2 = record.analysisV2 {
            return v2.diagnosis.errorCode
        }
        return ErrorCategory.normalize(record.errorType)
    }

    private func stableThinkingCode(for record: QuestionRecord) -> ThinkingErrorCode {
        if let v2 = record.analysisV2 {
            return v2.diagnosis.thinkingCode
        }
        return ThinkingErrorCode(rawValue: record.thinkingBug) ?? .unknown
    }

    private func stableTags(for record: QuestionRecord) -> [String] {
        if let v2 = record.analysisV2 {
            return v2.knowledgeTags
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }
        return record.tags
    }

    private func nonEmpty(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    /// 统计词频并按降序返回前 N
    private func frequency(_ items: [String], top: Int = 8) -> [(name: String, count: Int)] {
        var dict: [String: Int] = [:]
        for item in items {
            let key = item.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else { continue }
            dict[key, default: 0] += 1
        }
        return dict.sorted { $0.value > $1.value }
            .prefix(top)
            .map { (name: $0.key, count: $0.value) }
    }
}
