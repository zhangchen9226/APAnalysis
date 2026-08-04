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

    static func validate(_ catalog: PoliticalTheoryCatalog) -> [PoliticalTheoryValidationError] {
        var errors: [PoliticalTheoryValidationError] = []
        if catalog.schemaVersion != currentSchemaVersion {
            errors.append(.unsupportedSchema(catalog.schemaVersion))
        }
        let itemIDs = Set(catalog.items.map(\.id))
        if itemIDs.count != catalog.items.count {
            errors.append(.duplicateIDs)
        }
        for item in catalog.items {
            if item.publisher.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || item.sourceURL.scheme != "https" {
                errors.append(.missingSource)
            }
            if item.checkedDate.isEmpty {
                errors.append(.staleItem(item.id))
            }
        }
        for question in catalog.questions {
            guard question.options.indices.contains(question.correctIndex) else {
                errors.append(.invalidAnswer(question.id))
                continue
            }
            if question.sourceIDs.isEmpty
                || !question.sourceIDs.allSatisfy(itemIDs.contains) {
                errors.append(.missingSource)
            }
        }
        return errors
    }

    static func isValid(_ catalog: PoliticalTheoryCatalog) -> Bool {
        validate(catalog).isEmpty
    }
}
