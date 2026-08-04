import SwiftUI

/// 分组素材卡：标题、两行正文、标签、精选、N 个来源，展开显示用法与全部来源。
struct ShenlunMaterialRow: View {
    let group: ShenlunMaterialGroup
    let onToggleFeatured: () -> Void

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 8) {
                if !group.representative.usageInstruction.isEmpty {
                    Label(group.representative.usageInstruction, systemImage: "text.quote")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ForEach(group.records, id: \.id) { record in
                    HStack(spacing: 6) {
                        Image(systemName: "link")
                            .font(.caption2)
                        Text(record.sourceTitle)
                            .font(.caption)
                        if !record.sourceDate.isEmpty {
                            Text(record.sourceDate)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(.top, 6)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(group.representative.itemText)
                        .font(.callout.weight(.medium))
                        .lineLimit(2)
                    Spacer()
                    Button {
                        onToggleFeatured()
                    } label: {
                        Image(systemName: group.isFeatured ? "star.fill" : "star")
                            .foregroundStyle(group.isFeatured ? Color.yellow : Color.secondary)
                    }
                    .buttonStyle(.plain)
                }
                HStack(spacing: 6) {
                    Text(group.representative.category.rawValue)
                    Text(group.representative.role.rawValue)
                    Text(group.representative.position.rawValue)
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                Text("共 \(group.sourceCount) 个来源")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
