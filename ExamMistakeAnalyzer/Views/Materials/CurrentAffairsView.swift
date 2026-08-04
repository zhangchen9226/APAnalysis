import SwiftUI

/// 时政速览：主题摘要 + 带来源引用的测验（内容门禁通过前由开关控制显示）。
struct CurrentAffairsView: View {
    let snapshot: OfficialContentSnapshot?

    var body: some View {
        Group {
            if let payload = snapshot?.payload, !payload.records.isEmpty {
                List {
                    ForEach(payload.records.filter { $0.kind == .currentAffairs }) { record in
                        Section(record.normalizedFacts.first ?? record.id) {
                            ForEach(Array(record.normalizedFacts.enumerated()), id: \.offset) { _, fact in
                                Label(fact, systemImage: "checkmark.circle")
                                    .font(.callout)
                            }
                            HStack(spacing: 10) {
                                Text(record.officialPublisher)
                                Link("来源", destination: record.canonicalSourceURL)
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                }
                .platformGroupedListStyle()
            } else {
                ContentUnavailableView(
                    "时政内容尚未上线",
                    systemImage: "newspaper",
                    description: Text("内容合同与运营门禁通过后开放。")
                )
            }
        }
        .navigationTitle("时政速览")
    }
}
