import Foundation
import SwiftData

/// 素材筛选条件（各维度取交集）。
struct ShenlunMaterialFilter: Equatable {
    var query = ""
    var categories: Set<ShenlunMaterialCategory> = []
    var themeIDs: Set<String> = []
    var roles: Set<ShenlunArgumentRole> = []
    var positions: Set<ShenlunWritingPosition> = []
    var featuredOnly = false

    var hasActiveFilter: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !categories.isEmpty
            || !themeIDs.isEmpty
            || !roles.isEmpty
            || !positions.isEmpty
            || featuredOnly
    }

    mutating func clear() {
        self = ShenlunMaterialFilter()
    }
}

/// 语义分组后的 UI 素材组。
struct ShenlunMaterialGroup: Equatable {
    var groupKey: String
    var representative: ShenlunMaterialRecord
    var records: [ShenlunMaterialRecord]

    var sourceCount: Int { records.count }
    var isFeatured: Bool { !records.isEmpty && records.allSatisfy(\.isFeatured) }

    func matchesAll(_ filter: ShenlunMaterialFilter) -> Bool {
        if filter.featuredOnly && !isFeatured { return false }
        if !filter.categories.isEmpty, !filter.categories.contains(representative.category) {
            return false
        }
        if !filter.roles.isEmpty, !filter.roles.contains(representative.role) {
            return false
        }
        if !filter.positions.isEmpty, !filter.positions.contains(representative.position) {
            return false
        }
        if !filter.themeIDs.isEmpty,
           Set(representative.themeIDs).intersection(filter.themeIDs).isEmpty {
            return false
        }
        let query = filter.query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty {
            let haystack = representative.itemText
                + representative.usageInstruction
                + representative.sourceTitle
            if !haystack.localizedCaseInsensitiveContains(query) {
                return false
            }
        }
        return true
    }
}

/// 单篇文章分析状态（列表展示用）。
struct ShenlunArticleStatus: Identifiable, Equatable {
    var articleURL: String
    var state: ShenlunArticleState
    var acceptedCount: Int
    var analyzedAt: Date?

    var id: String { articleURL }
}

/// 素材库 ViewModel：精选优先、筛选取交集、分组切换精选。
@MainActor
final class ShenlunMaterialViewModel: ObservableObject {
    @Published var filter = ShenlunMaterialFilter()
    @Published private(set) var groups: [ShenlunMaterialGroup] = []
    @Published private(set) var articleStates: [ShenlunArticleStatus] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    private var repository: ShenlunMaterialRepository?

    init(
        repository: ShenlunMaterialRepository? = nil,
        records: [ShenlunMaterialRecord] = []
    ) {
        self.repository = repository
        self.groups = Self.buildGroups(from: records)
    }

    var visibleGroups: [ShenlunMaterialGroup] {
        groups.filter { $0.matchesAll(filter) }
    }

    func records(in groupKey: String) -> [ShenlunMaterialRecord] {
        groups.first { $0.groupKey == groupKey }?.records ?? []
    }

    func isFeatured(_ groupKey: String) -> Bool {
        groups.first { $0.groupKey == groupKey }?.isFeatured ?? false
    }

    func toggleFeatured(groupKey: String) async throws {
        if let repository {
            let target = !isFeatured(groupKey)
            try repository.setFeatured(groupKey: groupKey, featured: target)
            await reload()
        } else {
            for index in groups.indices where groups[index].groupKey == groupKey {
                for recordIndex in groups[index].records.indices {
                    groups[index].records[recordIndex].isFeatured.toggle()
                }
            }
        }
    }

    func reload() async {
        guard let repository else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let materials = try repository.materialRecords()
            let articles = try repository.articleRecords()
            groups = Self.buildGroups(from: materials)
            articleStates = articles.map {
                ShenlunArticleStatus(
                    articleURL: $0.articleURL,
                    state: ShenlunArticleState(rawValue: $0.stateRaw) ?? .pending,
                    acceptedCount: $0.acceptedCount,
                    analyzedAt: $0.analyzedAt
                )
            }
            errorMessage = nil
        } catch {
            errorMessage = "素材库读取失败：\(error.localizedDescription)"
        }
    }

    /// 视图生命周期注入 repository（@StateObject 无法在 init 读取 modelContext）。
    func configure(repository: ShenlunMaterialRepository) {
        guard self.repository == nil else { return }
        self.repository = repository
        Task { await reload() }
    }

    static func buildGroups(from records: [ShenlunMaterialRecord]) -> [ShenlunMaterialGroup] {
        let grouped = Dictionary(grouping: records, by: \.groupKey)
        return grouped
            .map { key, items in
                let representative = items.sorted { lhs, rhs in
                    if lhs.isFeatured != rhs.isFeatured { return lhs.isFeatured }
                    if lhs.priority != rhs.priority { return lhs.priority < rhs.priority }
                    if lhs.sourceExcerpt.count != rhs.sourceExcerpt.count {
                        return lhs.sourceExcerpt.count > rhs.sourceExcerpt.count
                    }
                    return lhs.sourceDate < rhs.sourceDate
                }.first ?? items[0]
                return ShenlunMaterialGroup(
                    groupKey: key,
                    representative: representative,
                    records: items.sorted { $0.sourceDate < $1.sourceDate }
                )
            }
            .sorted { lhs, rhs in
                if lhs.isFeatured != rhs.isFeatured { return lhs.isFeatured }
                if lhs.representative.priority != rhs.representative.priority {
                    return lhs.representative.priority < rhs.representative.priority
                }
                return lhs.representative.sourceDate < rhs.representative.sourceDate
            }
    }
}
