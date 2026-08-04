import Foundation

/// 内置方法卡目录：只消费已审核、带来源的包。
struct StudyCardStore {
    static let currentVersion = "1"

    static func loadBundled() -> [StudyCard] {
        guard let url = Bundle.main.url(
            forResource: "study_cards_v1",
            withExtension: "json"
        ),
        let data = try? Data(contentsOf: url) else {
            return []
        }
        return (try? JSONDecoder().decode([StudyCard].self, from: data)) ?? []
    }

    static func loadValidatedBundled() -> [StudyCard] {
        let cards = loadBundled()
        return validate(cards).isEmpty ? cards : []
    }

    static func validate(_ cards: [StudyCard]) -> [StudyCardValidationError] {
        var errors: [StudyCardValidationError] = []
        if Set(cards.map(\.id)).count != cards.count {
            errors.append(.duplicateIDs)
        }
        for card in cards {
            if card.front.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || card.back.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                errors.append(.emptyContent(card.id))
            }
            if !QuestionType.allCases.contains(card.module) {
                errors.append(.unknownModule(card.id))
            }
            if card.version != currentVersion {
                errors.append(.unsupportedVersion(card.id))
            }
            if card.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || card.reviewer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                errors.append(.emptyContent(card.id))
            }
        }
        return errors
    }

    static func isValid(_ cards: [StudyCard]) -> Bool {
        validate(cards).isEmpty
    }
}
