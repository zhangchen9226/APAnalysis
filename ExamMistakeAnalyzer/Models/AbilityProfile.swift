import Foundation

/// 单项能力指标：必须携带样本量、时间范围与来源；数据不足时显式说明。
struct AbilityMetric: Equatable, Identifiable {
    var id: String
    var title: String
    var value: Double?
    var sampleSize: Int
    var dateRange: ClosedRange<Date>?
    var sourceDescription: String
    var insufficientDataReason: String?
}

/// 证据分离的能力画像：各指标来自各自的数据源，绝不从错题集推导整体正确率。
struct AbilityProfile: Equatable {
    var paperAccuracy: AbilityMetric?
    var paperSpeed: AbilityMetric?
    var reviewRetention: AbilityMetric?
    var mistakeMasteryRate: AbilityMetric?
    var repeatedErrorRate: AbilityMetric?

    var supportedWeaknesses: [WeaknessRank] = []
    var moduleCounts: [(type: QuestionType, count: Int)] = []
    var errorRecurrence: [(code: ErrorCategory, count: Int)] = []
    var historicalCounts: (total: Int, mastered: Int, needsWork: Int) = (0, 0, 0)

    var metrics: [AbilityMetric] {
        [
            paperAccuracy,
            paperSpeed,
            reviewRetention,
            mistakeMasteryRate,
            repeatedErrorRate,
        ].compactMap { $0 }
    }
}
