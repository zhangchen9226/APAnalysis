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

        data.topErrorTypes = frequency(records.compactMap { nonEmpty($0.errorType) })
        data.topThinkingBugs = frequency(records.compactMap { nonEmpty($0.thinkingBug) })
        data.topTags = frequency(records.flatMap { $0.tags })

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

        return data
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
