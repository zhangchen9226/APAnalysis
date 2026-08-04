import Foundation

/// 政治理论学习/测验进度。
@MainActor
final class PoliticalTheoryViewModel: ObservableObject {
    @Published var catalog: PoliticalTheoryCatalog?
    @Published var searchText = ""
    @Published var errorMessage: String?
    @Published private var completedItemIDs: Set<String>

    private enum Key {
        static let completed = "political_theory_completed_items"
    }

    init(catalog: PoliticalTheoryCatalog? = PoliticalTheoryStore.loadBundled()) {
        self.catalog = catalog
        let stored = UserDefaults.standard.stringArray(forKey: Key.completed) ?? []
        self.completedItemIDs = Set(stored)
        if let catalog, !PoliticalTheoryStore.isValid(catalog) {
            self.errorMessage = "政治理论内容包未通过审核校验，暂不显示。"
            self.catalog = nil
        }
    }

    var filteredItems: [PoliticalTheoryItem] {
        guard let catalog else { return [] }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return catalog.items }
        return catalog.items.filter {
            $0.title.localizedCaseInsensitiveContains(query)
                || $0.shortExplanation.localizedCaseInsensitiveContains(query)
        }
    }

    var progress: Double {
        guard let catalog, !catalog.items.isEmpty else { return 0 }
        return Double(completedItemIDs.intersection(catalog.items.map(\.id)).count)
            / Double(catalog.items.count)
    }

    var hasIncompleteItems: Bool {
        guard let catalog else { return false }
        return catalog.items.contains { !completedItemIDs.contains($0.id) }
    }

    func isCompleted(_ itemID: String) -> Bool {
        completedItemIDs.contains(itemID)
    }

    func reloadProgress() {
        completedItemIDs = Set(
            UserDefaults.standard.stringArray(forKey: Key.completed) ?? []
        )
    }

    func markCompleted(itemID: String, eventStore: StudyEventStore? = nil) throws {
        guard !completedItemIDs.contains(itemID) else { return }
        if let eventStore {
            try eventStore.record(StudyEventRecord(
                kind: .political,
                occurredAt: .now,
                module: "politicalTheory",
                sourceID: itemID,
                planTaskKey: "\(DailyPlanBuilder.dateKey(for: .now, calendar: .beijingFixture))-political",
                attemptedCount: questions(for: itemID).count,
                correctCount: questions(for: itemID).count,
                outcome: "completed"
            ))
        }
        completedItemIDs.insert(itemID)
        UserDefaults.standard.set(Array(completedItemIDs), forKey: Key.completed)
    }

    func questions(for itemID: String) -> [PoliticalTheoryQuestion] {
        catalog?.questions.filter { $0.itemIDs.contains(itemID) } ?? []
    }
}
