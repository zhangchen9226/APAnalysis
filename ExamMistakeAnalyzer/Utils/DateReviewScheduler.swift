import Foundation

/// 间隔复习调度器。
/// 规则：
/// - 新错题（未复盘）：第 1 天复盘
/// - 未掌握 / 仍然不会：第 2 天再次复盘
/// - 待强化 / 有点理解：第 4 天复盘
/// - 已掌握：第 7 天抽查
enum DateReviewScheduler {

    /// 根据当前掌握状态，计算下一次复盘时间（以现在为基准）
    static func nextReviewDate(for status: MasteryStatus, from base: Date = .now) -> Date {
        let days: Int
        switch status {
        case .notReviewed: days = 1
        case .needsWork: days = 4
        case .mastered: days = 7
        }
        return Calendar.current.date(byAdding: .day, value: days, to: base) ?? base
    }

    /// 复盘后用户的自评结果
    enum ReviewOutcome {
        case stillConfused  // 仍然不会
        case partial        // 有点理解
        case mastered       // 已掌握

        var newStatus: MasteryStatus {
            switch self {
            case .stillConfused: return .needsWork
            case .partial: return .needsWork
            case .mastered: return .mastered
            }
        }

        /// 复盘后的下一次间隔天数
        var nextIntervalDays: Int {
            switch self {
            case .stillConfused: return 2
            case .partial: return 4
            case .mastered: return 7
            }
        }
    }

    /// 应用一次复盘结果到记录
    static func applyReview(_ record: QuestionRecord, outcome: ReviewOutcome, now: Date = .now) {
        record.reviewCount += 1
        record.lastReviewedAt = now
        record.masteryEnum = outcome.newStatus
        record.nextReviewAt = Calendar.current.date(byAdding: .day, value: outcome.nextIntervalDays, to: now)
        record.updatedAt = now
    }
}
