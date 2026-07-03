import Foundation
import Combine

/// 错题列表的筛选与搜索状态。
@MainActor
final class QuestionListViewModel: ObservableObject {
    @Published var searchText: String = ""
    @Published var selectedType: QuestionType? = nil
    @Published var selectedStatus: MasteryStatus? = nil
    @Published var selectedTag: String? = nil

    /// 对外提供过滤后的结果（输入来自 @Query 的全量数据）
    func filtered(_ records: [QuestionRecord]) -> [QuestionRecord] {
        records.filter { record in
            let matchSearch = searchText.isEmpty
                || record.stemSummary.localizedCaseInsensitiveContains(searchText)
                || record.tags.contains { $0.localizedCaseInsensitiveContains(searchText) }
            let matchType = selectedType == nil || record.typeEnum == selectedType
            let matchStatus = selectedStatus == nil || record.masteryEnum == selectedStatus
            let matchTag = selectedTag == nil || record.tags.contains(selectedTag!)
            return matchSearch && matchType && matchStatus && matchTag
        }
    }

    /// 收集所有出现过的标签（用于标签筛选器）
    func allTags(_ records: [QuestionRecord]) -> [String] {
        var set = Set<String>()
        records.forEach { set.formUnion($0.tags) }
        return set.sorted()
    }

    var hasActiveFilter: Bool {
        !searchText.isEmpty || selectedType != nil || selectedStatus != nil || selectedTag != nil
    }

    func clearFilters() {
        searchText = ""
        selectedType = nil
        selectedStatus = nil
        selectedTag = nil
    }
}
