import SwiftUI

/// 离线方法卡库：按模块与子类搜索。
struct StudyCardLibraryView: View {
    @State private var cards = StudyCardStore.loadValidatedBundled()
    @State private var query = ""

    private var filtered: [StudyCard] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return cards }
        return cards.filter {
            $0.front.localizedCaseInsensitiveContains(q)
                || $0.subtype.localizedCaseInsensitiveContains(q)
                || $0.module.rawValue.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        List {
            if cards.isEmpty {
                ContentUnavailableView(
                    "方法卡尚未安装或审核",
                    systemImage: "square.stack.3d.up",
                    description: Text("请检查内置数据文件是否打包进 App。")
                )
            } else {
                Section {
                    NavigationLink {
                        StudyCardReviewView(cards: cards)
                    } label: {
                        Label("复习全部到期卡片", systemImage: "rectangle.stack.badge.play")
                    }
                }
                Section {
                    ForEach(filtered) { card in
                        NavigationLink {
                            StudyCardReviewView(cards: [card])
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(card.front)
                                    .font(.callout.weight(.medium))
                                HStack {
                                    Text(card.module.rawValue)
                                    Text(card.subtype)
                                }
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("共 \(cards.count) 张已审核卡")
                }
            }
        }
        .platformGroupedListStyle()
        .navigationTitle("方法卡")
        .searchable(text: $query, prompt: "搜索方法卡")
    }
}
