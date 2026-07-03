import Foundation

/// 首页统计指标
struct DashboardMetrics {
    var todayNew: Int = 0
    var total: Int = 0
    var dueForReview: Int = 0
    var mastered: Int = 0
    var typeDistribution: [(type: QuestionType, count: Int)] = []
    var last7DaysTrend: [(date: Date, count: Int)] = []
}

/// 计算首页所需的各类统计数据。无状态，纯函数式计算。
struct DashboardViewModel {

    func metrics(from records: [QuestionRecord], now: Date = .now) -> DashboardMetrics {
        var m = DashboardMetrics()
        let calendar = Calendar.current

        m.total = records.count
        m.todayNew = records.filter { calendar.isDate($0.createdAt, inSameDayAs: now) }.count
        m.dueForReview = records.filter { $0.isDueForReview && $0.masteryEnum != .mastered }.count
        m.mastered = records.filter { $0.masteryEnum == .mastered }.count

        // 题型分布
        m.typeDistribution = QuestionType.allCases.map { type in
            (type, records.filter { $0.typeEnum == type }.count)
        }.filter { $0.1 > 0 }

        // 最近 7 天趋势（含今天）
        var trend: [(Date, Int)] = []
        for offset in (0..<7).reversed() {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: now) else { continue }
            let count = records.filter { calendar.isDate($0.createdAt, inSameDayAs: day) }.count
            trend.append((calendar.startOfDay(for: day), count))
        }
        m.last7DaysTrend = trend

        return m
    }
}
