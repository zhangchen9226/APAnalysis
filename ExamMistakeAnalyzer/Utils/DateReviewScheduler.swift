import Foundation

/// 遗留间隔复习门面：内部统一委托 `AdaptiveReviewScheduler`（3/7/15/30/60），
/// 避免详情改掌握度与复盘页使用两套口径。
enum DateReviewScheduler {

    /// 根据掌握状态计算下次复盘时间（与 Adaptive 表一致）。
    static func nextReviewDate(for status: MasteryStatus, from base: Date = .now) -> Date {
        let outcome: AdaptiveReviewOutcome
        switch status {
        case .notReviewed: outcome = .stillConfused
        case .needsWork: outcome = .partial
        case .mastered: outcome = .mastered
        }
        return AdaptiveReviewScheduler.transition(
            stage: 0,
            lapses: 0,
            outcome: outcome,
            now: base
        ).nextReviewAt
    }

    /// 复盘后用户的自评结果（映射到 Adaptive 结果）。
    enum ReviewOutcome {
        case stillConfused
        case partial
        case mastered

        var adaptive: AdaptiveReviewOutcome {
            switch self {
            case .stillConfused: return .stillConfused
            case .partial: return .partial
            case .mastered: return .mastered
            }
        }

        var newStatus: MasteryStatus {
            switch self {
            case .stillConfused, .partial: return .needsWork
            case .mastered: return .mastered
            }
        }

        var nextIntervalDays: Int {
            switch self {
            case .stillConfused: return 1
            case .partial: return 3
            case .mastered: return AdaptiveReviewScheduler.masteredIntervals[0]
            }
        }
    }

    /// 应用一次复盘结果到记录（与 ReviewViewModel 同一套转移规则）。
    static func applyReview(_ record: QuestionRecord, outcome: ReviewOutcome, now: Date = .now) {
        let transition = AdaptiveReviewScheduler.transition(
            stage: record.reviewStage,
            lapses: record.reviewLapseCount,
            outcome: outcome.adaptive,
            now: now
        )
        record.reviewCount += 1
        record.lastReviewedAt = now
        record.masteryEnum = outcome.newStatus
        record.reviewStage = transition.newStage
        record.reviewLapseCount = transition.newLapseCount
        record.nextReviewAt = transition.nextReviewAt
        record.updatedAt = now
    }
}
