import Foundation

/// 卡片复习：作答前答案隐藏；自评产生学习事件并调度下次复习。
@MainActor
final class StudyCardReviewViewModel: ObservableObject {
    @Published var dueCards: [StudyCard] = []
    @Published var currentIndex = 0
    @Published var isFlipped = false
    @Published var nextReviewDates: [String: Date] = [:]

    private enum Key {
        static let nextReview = "study_card_next_review_dates"
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: Key.nextReview),
           let decoded = try? JSONDecoder().decode([String: Date].self, from: data) {
            nextReviewDates = decoded
        }
    }

    var currentCard: StudyCard? {
        dueCards.indices.contains(currentIndex) ? dueCards[currentIndex] : nil
    }

    func start(cards: [StudyCard], now: Date = .now) {
        let due = cards.filter { card in
            guard let next = nextReviewDates[card.id] else { return true }
            return next <= now
        }
        dueCards = due
        currentIndex = 0
        isFlipped = false
    }

    func flip() {
        isFlipped.toggle()
    }

    func respond(
        confidence: StudyCardReviewConfidence,
        eventStore: StudyEventStore,
        now: Date = .now,
        calendar: Calendar = .beijingFixture
    ) throws {
        guard let card = currentCard else { return }
        let event = StudyEventRecord(
            kind: .reading,
            occurredAt: now,
            module: card.module.rawValue,
            sourceID: card.id,
            attemptedCount: 1,
            correctCount: confidence.rawValue >= 3 ? 1 : 0,
            outcome: "confidence-\(confidence.rawValue)"
        )
        try eventStore.record(event)

        let next = calendar.date(byAdding: .day, value: confidence.intervalDays, to: now)
            ?? now
        nextReviewDates[card.id] = next
        persist()
        advance()
    }

    private func advance() {
        isFlipped = false
        if currentIndex + 1 < dueCards.count {
            currentIndex += 1
        } else {
            currentIndex = dueCards.count
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(nextReviewDates) {
            UserDefaults.standard.set(data, forKey: Key.nextReview)
        }
    }
}
