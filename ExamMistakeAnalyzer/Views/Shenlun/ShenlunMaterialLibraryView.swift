import SwiftUI
import SwiftData

/// 精选优先、可筛选的素材库。
struct ShenlunMaterialLibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @StateObject private var vm = ShenlunMaterialViewModel()
    @State private var showFilters = false
    @State private var articles = OpinionArticleStore.load()

    var body: some View {
        VStack(spacing: 0) {
            if vm.groups.isEmpty {
                ContentUnavailableView(
                    "还没有申论素材",
                    systemImage: "tray",
                    description: Text("先在申论页面分析文章。")
                )
            } else {
                List {
                    Section {
                        ForEach(vm.visibleGroups, id: \.groupKey) { group in
                            ShenlunMaterialRow(group: group, articles: articles) {
                                Task {
                                    do {
                                        try await vm.toggleFeatured(groupKey: group.groupKey)
                                    } catch {
                                        vm.errorMessage = "精选状态保存失败：\(error.localizedDescription)"
                                    }
                                }
                            }
                        }
                    } header: {
                        Text("精选优先 · 共 \(vm.visibleGroups.count) 组")
                    }
                }
                .platformGroupedListStyle()
            }
            if let error = vm.errorMessage {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .padding()
            }
        }
        .navigationTitle("素材库")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showFilters = true
                } label: {
                    Label("筛选", systemImage: "line.3.horizontal.decrease.circle")
                }
                .accessibilityIdentifier("materials.filter")
            }
        }
        .sheet(isPresented: $showFilters) {
            ShenlunMaterialFilterSheet(filter: $vm.filter)
        }
        .onAppear {
            vm.configure(repository: ShenlunMaterialRepository(context: modelContext))
        }
    }
}
