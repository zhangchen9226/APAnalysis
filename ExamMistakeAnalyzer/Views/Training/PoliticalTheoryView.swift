import SwiftUI

/// 政治理论学习与测验入口。
struct PoliticalTheoryView: View {
    @StateObject private var vm = PoliticalTheoryViewModel()

    var body: some View {
        Group {
            if let error = vm.errorMessage {
                ContentUnavailableView(
                    "内容包尚未安装或审核",
                    systemImage: "exclamationmark.shield",
                    description: Text(error)
                )
            } else {
                List {
                    Section {
                        ProgressView(value: vm.progress)
                        Text("学习进度 \(Int(vm.progress * 100))%")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Section("专题") {
                        ForEach(vm.filteredItems) { item in
                            NavigationLink {
                                PoliticalTheoryTopicView(item: item, vm: vm)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.title)
                                        .font(.callout.weight(.medium))
                                    Text(item.category)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                .platformGroupedListStyle()
            }
        }
        .navigationTitle("政治理论")
        .searchable(text: $vm.searchText, prompt: "搜索专题")
    }
}
