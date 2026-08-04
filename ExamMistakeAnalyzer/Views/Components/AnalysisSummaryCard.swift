import SwiftUI

/// 核心分析首屏卡片：错因/思维标签 + 一句话诊断 + 证据 + 第一个行动 + 对照差异。
struct AnalysisSummaryCard: View {
    let analysis: AIAnalysisV2

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(analysis.diagnosis.errorCode.rawValue)
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Color.red.opacity(0.12))
                    .foregroundStyle(Color.red)
                    .clipShape(Capsule())
                Text(analysis.diagnosis.thinkingCode.rawValue)
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Color.orange.opacity(0.12))
                    .foregroundStyle(Color.orange)
                    .clipShape(Capsule())
            }

            Text(analysis.diagnosis.headline)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("analysis.headline")

            ForEach(analysis.diagnosis.evidence.prefix(2), id: \.self) { item in
                Label(item, systemImage: "checkmark.circle.fill")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            if let firstAction = analysis.actions.first, !firstAction.action.isEmpty {
                Label(firstAction.action, systemImage: "arrow.right.circle.fill")
                    .font(.callout.weight(.medium))
                    .accessibilityIdentifier("analysis.primaryAction")
            }

            if !analysis.contrast.decisiveDifference.isEmpty {
                Label(analysis.contrast.decisiveDifference, systemImage: "arrow.left.arrow.right")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// 可折叠详情区块（默认收起）。
struct ExpandableAnalysisSection<Content: View>: View {
    let title: String
    let systemImage: String
    let identifier: String
    @Binding var isExpanded: Bool
    let content: Content

    init(
        title: String,
        systemImage: String,
        identifier: String,
        isExpanded: Binding<Bool>,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.systemImage = systemImage
        self.identifier = identifier
        self._isExpanded = isExpanded
        self.content = content()
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            content
                .padding(.top, 8)
        } label: {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier(identifier)
        }
    }
}
