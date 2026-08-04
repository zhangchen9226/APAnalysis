import Foundation

/// 复盘自评结果。
enum AdaptiveReviewOutcome: String, Equatable, Codable, CaseIterable {
    case stillConfused
    case partial
    case mastered
}

/// 一次调度转移结果。
struct ReviewTransition: Equatable {
    var newStage: Int
    var newLapseCount: Int
    var intervalDays: Int
    var nextReviewAt: Date
}

/// 纯函数间隔复习调度器：
/// - 仍然不会：阶段归零、间隔 1 天、lapse +1
/// - 有点理解：阶段不变、间隔 3 天
/// - 已掌握：沿 3/7/15/30/60 天推进
struct AdaptiveReviewScheduler {
    static let masteredIntervals = [3, 7, 15, 30, 60]

    static func transition(
        stage: Int,
        lapses: Int,
        outcome: AdaptiveReviewOutcome,
        now: Date,
        calendar: Calendar = .beijingFixture
    ) -> ReviewTransition {
        switch outcome {
        case .stillConfused:
            return ReviewTransition(
                newStage: 0,
                newLapseCount: lapses + 1,
                intervalDays: 1,
                nextReviewAt: calendar.date(byAdding: .day, value: 1, to: now) ?? now
            )
        case .partial:
            return ReviewTransition(
                newStage: stage,
                newLapseCount: lapses,
                intervalDays: 3,
                nextReviewAt: calendar.date(byAdding: .day, value: 3, to: now) ?? now
            )
        case .mastered:
            let boundedStage = min(max(stage, 0), masteredIntervals.count - 1)
            let days = masteredIntervals[boundedStage]
            let nextStage = min(boundedStage + 1, masteredIntervals.count - 1)
            return ReviewTransition(
                newStage: nextStage,
                newLapseCount: lapses,
                intervalDays: days,
                nextReviewAt: calendar.date(byAdding: .day, value: days, to: now) ?? now
            )
        }
    }
}
