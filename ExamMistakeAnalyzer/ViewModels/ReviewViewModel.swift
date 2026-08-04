import Foundation
import Combine

/// 复盘训练状态机。
@MainActor
final class ReviewViewModel: ObservableObject {
    @Published var queue: [QuestionRecord] = []
    @Published var currentIndex: Int = 0

    @Published var selectedAnswer: String = ""   // 用户本次重新选择的答案
    @Published var hasSubmitted = false          // 是否已提交、可展示答案
    @Published var finished = false
    @Published var errorMessage: String?

    private let now: Date
    private let calendar: Calendar

    init(now: Date = .now, calendar: Calendar = .beijingFixture) {
        self.now = now
        self.calendar = calendar
    }

    var current: QuestionRecord? {
        guard currentIndex < queue.count else { return nil }
        return queue[currentIndex]
    }

    var progressText: String {
        guard !queue.isEmpty else { return "" }
        return "\(min(currentIndex + 1, queue.count)) / \(queue.count)"
    }

    /// 到期队列：nextReviewAt <= now；缺失日期确定性补排（次日）。
    func queue(from records: [QuestionRecord]) -> [QuestionRecord] {
        records
            .map { record in
                let scheduled = record.nextReviewAt
                    ?? Self.defaultFirstReview(createdAt: record.createdAt, calendar: calendar)
                return (record, scheduled)
            }
            .filter { $0.1 <= now }
            .sorted { lhs, rhs in
                if lhs.1 != rhs.1 { return lhs.1 < rhs.1 }
                if lhs.0.reviewLapseCount != rhs.0.reviewLapseCount {
                    return lhs.0.reviewLapseCount > rhs.0.reviewLapseCount
                }
                return lhs.0.createdAt < rhs.0.createdAt
            }
            .map(\.0)
    }

    static func defaultFirstReview(createdAt: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: 1, to: createdAt) ?? createdAt
    }

    /// 从到期错题中构建队列（最多 limit 题）。
    func start(from records: [QuestionRecord], limit: Int = 10) {
        queue = Array(queue(from: records).prefix(limit))
        currentIndex = 0
        selectedAnswer = ""
        hasSubmitted = false
        finished = queue.isEmpty
    }

    func submit() {
        guard current != nil else { return }
        hasSubmitted = true
    }

    var isCorrect: Bool {
        guard let current else { return false }
        return !selectedAnswer.isEmpty &&
            selectedAnswer.uppercased() == current.correctAnswer.uppercased()
    }

    /// 用户自评后写回调度状态与学习事件（同一 context 一次保存），再进入下一题。
    @discardableResult
    func record(
        outcome: AdaptiveReviewOutcome,
        storage: StorageService,
        eventStore: StudyEventStore
    ) -> ReviewEvent? {
        var madeEvent: ReviewEvent?
        if let current {
            let stageBefore = current.reviewStage
            let transition = AdaptiveReviewScheduler.transition(
                stage: current.reviewStage,
                lapses: current.reviewLapseCount,
                outcome: outcome,
                now: now,
                calendar: calendar
            )
            current.reviewStage = transition.newStage
            current.reviewLapseCount = transition.newLapseCount
            current.reviewCount += 1
            current.lastReviewedAt = now
            current.nextReviewAt = transition.nextReviewAt
            current.masteryEnum = outcome == .mastered ? .mastered : .needsWork
            current.updatedAt = now

            let event = ReviewEvent.make(
                questionID: current.id,
                stageBefore: stageBefore,
                transition: transition,
                outcome: outcome,
                wasCorrect: isCorrect,
                now: now
            )
            madeEvent = event

            eventStore.insert(StudyEventRecord(
                kind: .review,
                occurredAt: now,
                module: current.typeEnum.rawValue,
                sourceID: current.id.uuidString,
                planTaskKey: "\(DailyPlanBuilder.dateKey(for: now, calendar: calendar))-due-review",
                attemptedCount: 1,
                correctCount: isCorrect ? 1 : 0,
                outcome: outcome.rawValue,
                metadata: [
                    "stageBefore": "\(stageBefore)",
                    "stageAfter": "\(transition.newStage)",
                    "intervalDays": "\(transition.intervalDays)"
                ]
            ))
            do {
                try storage.context.save()
                errorMessage = nil
            } catch {
                storage.context.rollback()
                errorMessage = "复盘结果保存失败，请重试：\(error.localizedDescription)"
                return nil
            }
        }
        advance()
        return madeEvent
    }

    private func advance() {
        selectedAnswer = ""
        hasSubmitted = false
        if currentIndex + 1 < queue.count {
            currentIndex += 1
        } else {
            finished = true
        }
    }
}
