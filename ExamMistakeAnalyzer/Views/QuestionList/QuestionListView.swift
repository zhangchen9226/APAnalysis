import SwiftUI
import SwiftData

struct QuestionListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \QuestionRecord.createdAt, order: .reverse) private var records: [QuestionRecord]

    @StateObject private var vm = QuestionListViewModel()
    @State private var showAddSheet = false

    private var filtered: [QuestionRecord] { vm.filtered(records) }

    var body: some View {
        NavigationStack {
            Group {
                if records.isEmpty {
                    EmptyStateView(
                        systemImage: "tray",
                        title: "还没有错题",
                        subtitle: "点击右上角 + 添加你的第一道错题"
                    )
                } else {
                    List {
                        filterBar
                        ForEach(filtered) { record in
                            NavigationLink {
                                QuestionDetailView(record: record)
                            } label: {
                                QuestionRowView(record: record)
                            }
                        }
                        .onDelete(perform: delete)

                        if filtered.isEmpty {
                            Text("没有符合筛选条件的错题")
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                    }
                    .platformGroupedListStyle()
                }
            }
            .navigationTitle("错题列表")
            .searchable(text: $vm.searchText, prompt: "搜索题干或标签")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showAddSheet = true } label: { Image(systemName: "plus") }
                }
                if vm.hasActiveFilter {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("清除筛选") { vm.clearFilters() }
                    }
                }
            }
            .sheet(isPresented: $showAddSheet) { AddQuestionView() }
        }
    }

    // MARK: - 筛选条
    private var filterBar: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    // 题型筛选
                    Menu {
                        Button("全部题型") { vm.selectedType = nil }
                        ForEach(QuestionType.allCases) { type in
                            Button(type.rawValue) { vm.selectedType = type }
                        }
                    } label: {
                        FilterPill(text: vm.selectedType?.rawValue ?? "题型", active: vm.selectedType != nil)
                    }

                    // 状态筛选
                    Menu {
                        Button("全部状态") { vm.selectedStatus = nil }
                        ForEach(MasteryStatus.allCases) { status in
                            Button(status.rawValue) { vm.selectedStatus = status }
                        }
                    } label: {
                        FilterPill(text: vm.selectedStatus?.rawValue ?? "状态", active: vm.selectedStatus != nil)
                    }

                    // 标签筛选
                    let tags = vm.allTags(records)
                    if !tags.isEmpty {
                        Menu {
                            Button("全部标签") { vm.selectedTag = nil }
                            ForEach(tags, id: \.self) { tag in
                                Button(tag) { vm.selectedTag = tag }
                            }
                        } label: {
                            FilterPill(text: vm.selectedTag ?? "标签", active: vm.selectedTag != nil)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .listRowInsets(EdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12))
        }
    }

    private func delete(at offsets: IndexSet) {
        let storage = StorageService(context: modelContext)
        for index in offsets {
            storage.delete(filtered[index])
        }
    }
}

private struct FilterPill: View {
    let text: String
    let active: Bool
    var body: some View {
        HStack(spacing: 4) {
            Text(text).font(.caption.weight(.medium))
            Image(systemName: "chevron.down").font(.caption2)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(active ? Color.accentColor.opacity(0.18) : Color.platformTertiaryFill)
        .foregroundStyle(active ? Color.accentColor : .primary)
        .clipShape(Capsule())
    }
}

#Preview {
    QuestionListView()
        .environmentObject(AppSettings())
        .modelContainer(for: QuestionRecord.self, inMemory: true)
}
