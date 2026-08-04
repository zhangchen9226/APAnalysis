import SwiftUI

/// 单篇文章分析状态与操作。
struct ShenlunArticleAnalysisView: View {
    let article: OpinionArticle
    let status: ShenlunArticleStatus?
    let onAnalyze: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text(article.title)
                    .font(.headline)
                    .lineLimit(2)
                HStack(spacing: 8) {
                    Text(article.date)
                    Text("\(article.paragraphs.count) 段")
                    stateBadge
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            if needsAction {
                Button("重新分析", action: onAnalyze)
                    .buttonStyle(.bordered)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var stateBadge: some View {
        switch status?.state ?? .pending {
        case .succeeded:
            Label("已分析", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .partial:
            Label("部分成功", systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange)
        case .failed:
            Label("失败", systemImage: "xmark.circle")
                .foregroundStyle(.red)
        case .legacyNeedsReanalysis:
            Label("需重新分析", systemImage: "arrow.clockwise")
                .foregroundStyle(.orange)
        case .running:
            Label("分析中", systemImage: "ellipsis.circle")
                .foregroundStyle(.blue)
        case .pending:
            Label("未分析", systemImage: "clock")
                .foregroundStyle(.secondary)
        }
    }

    private var needsAction: Bool {
        switch status?.state ?? .pending {
        case .failed, .partial, .legacyNeedsReanalysis:
            return true
        default:
            return false
        }
    }
}
