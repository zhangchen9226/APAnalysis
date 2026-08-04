import SwiftUI

/// 素材筛选：各维度取交集，可一键清除。
struct ShenlunMaterialFilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var filter: ShenlunMaterialFilter

    var body: some View {
        NavigationStack {
            Form {
                Section("搜索") {
                    TextField("素材/用法/来源标题", text: $filter.query)
                        .plainTextInput()
                }
                Section("类别") {
                    ForEach(ShenlunMaterialCategory.allCases, id: \.self) { category in
                        Toggle(category.rawValue, isOn: binding(for: category))
                    }
                }
                Section("角色") {
                    ForEach(ShenlunArgumentRole.allCases, id: \.self) { role in
                        Toggle(role.rawValue, isOn: binding(for: role))
                    }
                }
                Section("写作位置") {
                    ForEach(ShenlunWritingPosition.allCases, id: \.self) { position in
                        Toggle(position.rawValue, isOn: binding(for: position))
                    }
                }
                Section("主题 ID（逗号分隔）") {
                    TextField("grassroots,digital", text: themeIDsText)
                        .plainTextInput()
                }
                Section {
                    Toggle("只看精选", isOn: $filter.featuredOnly)
                }
            }
            .navigationTitle("筛选素材")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("清除") { filter.clear() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func binding(for category: ShenlunMaterialCategory) -> Binding<Bool> {
        Binding(
            get: { filter.categories.contains(category) },
            set: { included in
                if included {
                    filter.categories.insert(category)
                } else {
                    filter.categories.remove(category)
                }
            }
        )
    }

    private func binding(for role: ShenlunArgumentRole) -> Binding<Bool> {
        Binding(
            get: { filter.roles.contains(role) },
            set: { included in
                if included {
                    filter.roles.insert(role)
                } else {
                    filter.roles.remove(role)
                }
            }
        )
    }

    private func binding(for position: ShenlunWritingPosition) -> Binding<Bool> {
        Binding(
            get: { filter.positions.contains(position) },
            set: { included in
                if included {
                    filter.positions.insert(position)
                } else {
                    filter.positions.remove(position)
                }
            }
        )
    }

    private var themeIDsText: Binding<String> {
        Binding(
            get: { filter.themeIDs.joined(separator: ",") },
            set: { newValue in
                filter.themeIDs = Set(
                    newValue
                        .components(separatedBy: ",")
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                )
            }
        )
    }
}
