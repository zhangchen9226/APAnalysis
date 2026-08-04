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

/// 模块计数（避免 tuple 无法合成 Equatable）。
struct ModuleCount: Equatable, Identifiable {
    var type: QuestionType
    var count: Int
    var id: String { type.rawValue }
}

/// 错因复发计数。
struct ErrorRecurrenceCount: Equatable, Identifiable {
    var code: ErrorCategory
    var count: Int
    var id: String { code.rawValue }
}

/// 历史掌握分布。
struct HistoricalMasteryCounts: Equatable {
    var total: Int
    var mastered: Int
    var needsWork: Int
}

/// 证据分离的能力画像：各指标来自各自的数据源，绝不从错题集推导整体正确率。
struct AbilityProfile: Equatable {
    var paperAccuracy: AbilityMetric?
    var paperSpeed: AbilityMetric?
    var reviewRetention: AbilityMetric?
    var mistakeMasteryRate: AbilityMetric?
    var repeatedErrorRate: AbilityMetric?

    var supportedWeaknesses: [WeaknessRank] = []
    var moduleCounts: [ModuleCount] = []
    var errorRecurrence: [ErrorRecurrenceCount] = []
    var historicalCounts = HistoricalMasteryCounts(total: 0, mastered: 0, needsWork: 0)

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
