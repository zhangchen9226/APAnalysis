import Foundation
import SwiftUI

/// 分组素材卡：标题、两行正文、标签、精选、N 个来源，展开显示用法与全部来源。
struct ShenlunMaterialRow: View {
    let group: ShenlunMaterialGroup
    let articles: [OpinionArticle]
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
                    if let article = articles.first(where: { $0.url == record.sourceURL }) {
                        NavigationLink {
                            ShenlunMaterialSourceView(article: article, record: record)
                        } label: {
                            sourceLabel(record)
                        }
                    } else if let url = URL(string: record.sourceURL) {
                        Link(destination: url) { sourceLabel(record) }
                    } else {
                        sourceLabel(record)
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
        .accessibilityElement(children: .contain)
    }

    private func sourceLabel(_ record: ShenlunMaterialRecord) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "link")
                .font(.caption2)
            Text(record.sourceTitle.isEmpty ? "查看来源" : record.sourceTitle)
                .font(.caption)
            if !record.sourceDate.isEmpty {
                Text(record.sourceDate)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct ShenlunMaterialSourceView: View {
    let article: OpinionArticle
    let record: ShenlunMaterialRecord
    @Environment(\.appTheme) private var theme

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(article.title)
                        .font(.title2.weight(.bold))
                    HStack {
                        Text(article.date)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if let url = URL(string: record.sourceURL) {
                            Link("打开在线来源", destination: url)
                        }
                    }
                    CardContainer {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(
                                locationIsValid ? "素材原文定位" : "原文已变化，无法可靠定位",
                                systemImage: locationIsValid ? "scope" : "exclamationmark.triangle"
                            )
                            .font(.headline)
                            .foregroundStyle(locationIsValid ? Color.primary : Color.orange)
                            Text(record.sourceExcerpt.isEmpty ? "该素材来自旧版数据，需要重新分析。" : record.sourceExcerpt)
                                .font(.callout.weight(.medium))
                                .textSelection(.enabled)
                            if !locationIsValid {
                                Text("请重新分析本文后再使用定位结果；当前不会高亮相近表述。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    ForEach(Array(article.paragraphs.enumerated()), id: \.offset) { index, paragraph in
                        highlighted(paragraph, at: index)
                            .font(.body)
                            .lineSpacing(6)
                            .textSelection(.enabled)
                            .id(index)
                    }
                }
                .padding()
            }
            .background(theme.background)
            .onAppear {
                guard locationIsValid else { return }
                DispatchQueue.main.async {
                    proxy.scrollTo(record.paragraphIndex, anchor: .center)
                }
            }
        }
        .navigationTitle("原文定位")
        .inlineNavigationTitle()
    }

    private func highlighted(_ paragraph: String, at index: Int) -> Text {
        guard locationIsValid, index == record.paragraphIndex else { return Text(paragraph) }
        let source = paragraph as NSString
        let range = NSRange(location: record.utf16Location, length: record.utf16Length)
        let before = AttributedString(source.substring(to: range.location))
        var match = AttributedString(source.substring(with: range))
        let after = AttributedString(source.substring(from: NSMaxRange(range)))
        match.backgroundColor = .yellow.opacity(0.45)
        return Text(before + match + after)
    }

    private var locationIsValid: Bool {
        guard record.articleFingerprint != "legacy-unverified",
              record.articleFingerprint == ShenlunContextSelector.context(for: article).fingerprint,
              article.paragraphs.indices.contains(record.paragraphIndex),
              record.utf16Location >= 0,
              record.utf16Length > 0 else {
            return false
        }
        let paragraph = article.paragraphs[record.paragraphIndex] as NSString
        let range = NSRange(location: record.utf16Location, length: record.utf16Length)
        guard NSMaxRange(range) <= paragraph.length else { return false }
        return paragraph.substring(with: range) == record.sourceExcerpt
    }
}
