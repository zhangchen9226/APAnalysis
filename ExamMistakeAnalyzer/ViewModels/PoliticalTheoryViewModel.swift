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

    func isCompleted(_ itemID: String) -> Bool {
        completedItemIDs.contains(itemID)
    }

    func markCompleted(itemID: String) {
        completedItemIDs.insert(itemID)
        UserDefaults.standard.set(Array(completedItemIDs), forKey: Key.completed)
    }

    func questions(for itemID: String) -> [PoliticalTheoryQuestion] {
        catalog?.questions.filter { $0.itemIDs.contains(itemID) } ?? []
    }
}
