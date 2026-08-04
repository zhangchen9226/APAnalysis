import SwiftUI

/// AI 辅助反馈（非官方评分）。
struct ShenlunFeedbackView: View {
    let feedback: ShenlunFeedbackV2

    var body: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                Label(feedback.displayTitle, systemImage: "sparkles")
                    .font(.headline)
                    .foregroundStyle(.purple)
                Text(feedback.summary)
                    .font(.callout)
                section("优点", items: feedback.strengths, color: .green)
                section("不足", items: feedback.weaknesses, color: .orange)
                section("建议", items: feedback.suggestions, color: .blue)
                Text(feedback.disclaimer)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func section(_ title: String, items: [String], color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold))
            ForEach(items, id: \.self) { item in
                Label(item, systemImage: "circle.fill")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
