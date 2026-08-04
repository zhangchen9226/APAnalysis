import Foundation

/// 政治理论内容包：只消费带来源、带日期的已审核包。
struct PoliticalTheoryStore {
    static let currentSchemaVersion = 1

    static func loadBundled() -> PoliticalTheoryCatalog? {
        guard let url = Bundle.main.url(
            forResource: "political_theory_v1",
            withExtension: "json"
        ),
        let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? JSONDecoder().decode(PoliticalTheoryCatalog.self, from: data)
    }

    static func validate(
        _ catalog: PoliticalTheoryCatalog,
        now: Date = .now,
        maximumAgeDays: Int = 180
    ) -> [PoliticalTheoryValidationError] {
        var errors: [PoliticalTheoryValidationError] = []
        if catalog.schemaVersion != currentSchemaVersion {
            errors.append(.unsupportedSchema(catalog.schemaVersion))
        }
        let itemIDs = Set(catalog.items.map(\.id))
        let questionIDs = Set(catalog.questions.map(\.id))
        if itemIDs.count != catalog.items.count || questionIDs.count != catalog.questions.count {
            errors.append(.duplicateIDs)
        }
        for item in catalog.items {
            if item.publisher.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || item.sourceURL.scheme != "https" {
                errors.append(.missingSource)
            }
            if !isRecent(item.checkedDate, now: now, maximumAgeDays: maximumAgeDays) {
                errors.append(.staleItem(item.id))
            }
        }
        for question in catalog.questions {
            guard question.options.indices.contains(question.correctIndex) else {
                errors.append(.invalidAnswer(question.id))
                continue
            }
            if question.sourceIDs.isEmpty
                || !question.sourceIDs.allSatisfy(itemIDs.contains)
                || question.itemIDs.isEmpty
                || !question.itemIDs.allSatisfy(itemIDs.contains) {
                errors.append(.missingSource)
            }
        }
        return errors
    }

    private static func isRecent(_ value: String, now: Date, maximumAgeDays: Int) -> Bool {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: value),
              let cutoff = Calendar(identifier: .gregorian)
                .date(byAdding: .day, value: -maximumAgeDays, to: now) else { return false }
        return date >= cutoff && date <= now
    }

    static func isValid(_ catalog: PoliticalTheoryCatalog) -> Bool {
        validate(catalog).isEmpty
    }
}
