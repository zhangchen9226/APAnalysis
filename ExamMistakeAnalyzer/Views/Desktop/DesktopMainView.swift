#if os(macOS)
import SwiftUI
import SwiftData

/// macOS 桌面端根视图：三栏 NavigationSplitView。
/// - 左：功能侧边栏；中：错题列表（选某项后进入详情）；右：详情/具体页面。
struct DesktopMainView: View {
    @Environment(\.modelContext) private var modelContext

    enum Section: Hashable {
        case dashboard, list, review, statistics, settings
    }

    @State private var selection: Section? = .dashboard
    @State private var selectedRecord: QuestionRecord?
    @State private var showAddSheet = false

    var body: some View {
        NavigationSplitView {
            sidebar
        } content: {
            content
        } detail: {
            detail
        }
        .sheet(isPresented: $showAddSheet) { AddQuestionView() }
        .frame(minWidth: 900, minHeight: 600)
        // 接收菜单命令（导入/导出/添加/设置）的全局通知
        .onReceive(NotificationCenter.default.publisher(for: .appCommandAddQuestion)) { _ in
            showAddSheet = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .appCommandShowSettings)) { _ in
            selection = .settings
        }
    }

    // MARK: - 左侧：功能导航
    private var sidebar: some View {
        List(selection: $selection) {
            Label("首页", systemImage: "house").tag(Section.dashboard)
            Label("错题列表", systemImage: "list.bullet.rectangle").tag(Section.list)
            Label("复盘训练", systemImage: "arrow.triangle.2.circlepath").tag(Section.review)
            Label("统计分析", systemImage: "chart.bar.xaxis").tag(Section.statistics)
            Label("设置", systemImage: "gearshape").tag(Section.settings)
        }
        .navigationTitle("行测错题分析")
        .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 240)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showAddSheet = true
                } label: {
                    Label("添加错题", systemImage: "plus")
                }
            }
        }
    }

    // MARK: - 中栏：根据 selection 显示对应内容
    @ViewBuilder
    private var content: some View {
        switch selection {
        case .dashboard, .none:
            DashboardView()
        case .list:
            DesktopQuestionList(selection: $selectedRecord)
        case .review:
            ReviewView()
        case .statistics:
            StatisticsView()
        case .settings:
            SettingsView()
        }
    }

    // MARK: - 右栏：列表场景下展示详情
    @ViewBuilder
    private var detail: some View {
        if selection == .list, let record = selectedRecord {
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
