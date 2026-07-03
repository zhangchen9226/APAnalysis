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

    var current: QuestionRecord? {
        guard currentIndex < queue.count else { return nil }
        return queue[currentIndex]
    }

    var progressText: String {
        guard !queue.isEmpty else { return "" }
        return "\(min(currentIndex + 1, queue.count)) / \(queue.count)"
    }

    /// 从「未复盘 / 待强化」错题中随机抽取若干题构建队列
    func start(from records: [QuestionRecord], limit: Int = 10) {
        let pool = records.filter {
            $0.masteryEnum == .notReviewed || $0.masteryEnum == .needsWork
        }
        queue = Array(pool.shuffled().prefix(limit))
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

    /// 用户自评后写回记录并进入下一题
    func record(outcome: DateReviewScheduler.ReviewOutcome, storage: StorageService) {
        if let current {
            DateReviewScheduler.applyReview(current, outcome: outcome)
            storage.save()
        }
        advance()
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
