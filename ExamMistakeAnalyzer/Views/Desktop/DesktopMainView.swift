#if os(macOS)
import SwiftUI
import SwiftData

/// macOS 桌面端根视图：三栏 NavigationSplitView，与 iOS 共用 AppSection 信息架构。
/// - 左：五大产品区；中：各区内容；右：错题详情（仅错题区）。
struct DesktopMainView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var navigation: AppNavigationState

    @State private var selectedRecord: QuestionRecord?

    var body: some View {
        NavigationSplitView {
            sidebar
        } content: {
            content
        } detail: {
            detail
        }
        .sheet(item: $navigation.presentedSheet) { sheet in
            switch sheet {
            case .addQuestion:
                AddQuestionView()
            }
        }
        .frame(minWidth: 900, minHeight: 600)
        // 接收菜单命令（导入/导出/添加/设置）的全局通知
        .onReceive(NotificationCenter.default.publisher(for: .appCommandAddQuestion)) { _ in
            navigation.showAddQuestion()
        }
        .onReceive(NotificationCenter.default.publisher(for: .appCommandShowSettings)) { _ in
            navigation.selectedSection = .profile
        }
    }

    // MARK: - 左侧：五大产品区
    private var sidebar: some View {
        List(selection: $navigation.selectedSection) {
            ForEach(AppSection.allCases) { section in
                Label(section.title, systemImage: section.systemImage)
                    .tag(section)
            }
        }
        .navigationTitle("行测错题分析")
        .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 240)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    navigation.showAddQuestion()
                } label: {
                    Label("添加错题", systemImage: "plus")
                }
            }
        }
    }

    // MARK: - 中栏：根据选中区显示对应内容
    @ViewBuilder
    private var content: some View {
        switch navigation.selectedSection {
        case .today:
            NavigationStack { DashboardView() }
        case .questions:
            DesktopQuestionList(selection: $selectedRecord)
        case .training:
            NavigationStack { TrainingHubView() }
        case .materials:
            NavigationStack { MaterialsHubView() }
        case .profile:
            NavigationStack { ProfileHubView() }
        }
    }

    // MARK: - 右栏：错题区展示详情
    @ViewBuilder
    private var detail: some View {
        if navigation.selectedSection == .questions, let record = selectedRecord {
            QuestionDetailView(record: record)
        } else {
            ContentUnavailableView(
                "选择左侧功能或一道错题",
                systemImage: "rectangle.split.3x1",
                description: Text("在错题列表中选中一项后，将在此处展示详情、AI 分析与复盘信息。")
            )
        }
    }
}

/// macOS 列表：扁平 List + 支持拖入 JSON 导入；选中项通过 binding 传出。
private struct DesktopQuestionList: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \QuestionRecord.createdAt, order: .reverse) private var records: [QuestionRecord]
    @StateObject private var vm = QuestionListViewModel()
    @Binding var selection: QuestionRecord?

    var body: some View {
        Group {
            if records.isEmpty {
                ContentUnavailableView(
                    "还没有错题",
                    systemImage: "tray",
                    description: Text("点击左上角「添加错题」或拖入题目图片开始。")
                )
            } else {
                List(selection: $selection) {
                    ForEach(vm.filtered(records), id: \.self) { record in
                        QuestionRowView(record: record).tag(record)
                    }
                    .onDelete(perform: delete)
                }
                .platformGroupedListStyle()
            }
        }
        .searchable(text: $vm.searchText, prompt: "搜索题干或标签")
        .navigationTitle("错题列表")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("全部题型") { vm.selectedType = nil }
                    ForEach(QuestionType.allCases) { t in
                        Button(t.rawValue) { vm.selectedType = t }
                    }
                } label: {
                    Label(vm.selectedType?.rawValue ?? "题型", systemImage: "line.3.horizontal.decrease.circle")
                }
                Menu {
                    Button("全部状态") { vm.selectedStatus = nil }
                    ForEach(MasteryStatus.allCases) { s in
                        Button(s.rawValue) { vm.selectedStatus = s }
                    }
                } label: {
                    Label(vm.selectedStatus?.rawValue ?? "状态", systemImage: "checkmark.circle")
                }
            }
        }
    }

    private func delete(at offsets: IndexSet) {
        let storage = StorageService(context: modelContext)
        let filtered = vm.filtered(records)
        for i in offsets { storage.delete(filtered[i]) }
    }
}
#endif
