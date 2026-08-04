import Foundation

/// 一次间隔复盘事件的值对象（计划 Task 21 合同）。
/// 持久化层使用 `StudyEventRecord`（kind == .review）；本类型供调度与测试断言。
struct ReviewEvent: Equatable, Identifiable, Codable {
    var id: UUID
    var questionID: UUID
    var occurredAt: Date
    var outcome: AdaptiveReviewOutcome
    var stageBefore: Int
    var stageAfter: Int
    var lapseCountAfter: Int
    var nextReviewAt: Date
    var wasCorrect: Bool?

    init(
        id: UUID = UUID(),
        questionID: UUID,
        occurredAt: Date = .now,
        outcome: AdaptiveReviewOutcome,
        stageBefore: Int,
        stageAfter: Int,
        lapseCountAfter: Int,
        nextReviewAt: Date,
        wasCorrect: Bool? = nil
    ) {
        self.id = id
        self.questionID = questionID
        self.occurredAt = occurredAt
        self.outcome = outcome
        self.stageBefore = stageBefore
        self.stageAfter = stageAfter
        self.lapseCountAfter = lapseCountAfter
        self.nextReviewAt = nextReviewAt
        self.wasCorrect = wasCorrect
    }

    /// 从调度转移与题目构造事件。
    static func make(
        questionID: UUID,
        stageBefore: Int,
        transition: ReviewTransition,
        outcome: AdaptiveReviewOutcome,
        wasCorrect: Bool?,
        now: Date = .now
    ) -> ReviewEvent {
        ReviewEvent(
            questionID: questionID,
            occurredAt: now,
            outcome: outcome,
            stageBefore: stageBefore,
            stageAfter: transition.newStage,
            lapseCountAfter: transition.newLapseCount,
            nextReviewAt: transition.nextReviewAt,
            wasCorrect: wasCorrect
        )
    }
}
