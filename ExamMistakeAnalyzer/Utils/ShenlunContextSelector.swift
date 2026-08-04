import Foundation
import CryptoKit

/// 带原文段落索引的上下文片段。
struct ShenlunContextSection: Equatable {
    var originalIndex: Int
    var text: String
}

/// 单篇文章的完整/精选上下文 + 正文指纹。
struct ShenlunArticleContext: Equatable {
    var articleURL: String
    var title: String
    var date: String
    var sections: [ShenlunContextSection]
    var fingerprint: String
    var isComplete: Bool
}

/// 上下文选择：内置文章（≤6000 字）整篇发送；长文选首/末段 + 高信息密度段，保留原始索引。
struct ShenlunContextSelector {
    private static let completeThreshold = 6_000

    static func context(for article: OpinionArticle) -> ShenlunArticleContext {
        let paragraphs = article.paragraphs.isEmpty
            ? article.content.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            : article.paragraphs
        let fullText = paragraphs.joined(separator: "\n")
        let fingerprint = sha256(fullText)

        guard fullText.count > completeThreshold, paragraphs.count > 2 else {
            return ShenlunArticleContext(
                articleURL: article.url,
                title: article.title,
                date: article.date,
                sections: paragraphs.enumerated().map {
                    ShenlunContextSection(originalIndex: $0.offset, text: $0.element)
                },
                fingerprint: fingerprint,
                isComplete: true
            )
        }

        var selected: [ShenlunContextSection] = []
        if let first = paragraphs.first {
            selected.append(ShenlunContextSection(originalIndex: 0, text: first))
        }
        let middle = paragraphs
            .dropFirst()
            .dropLast()
            .enumerated()
            .sorted { $0.element.count > $1.element.count }
            .prefix(4)
            .sorted { $0.offset < $1.offset }
        selected.append(contentsOf: middle.map {
            ShenlunContextSection(originalIndex: $0.offset + 1, text: $0.element)
        })
        if let last = paragraphs.last,
           !selected.contains(where: { $0.originalIndex == paragraphs.count - 1 }) {
            selected.append(ShenlunContextSection(
                originalIndex: paragraphs.count - 1,
                text: last
            ))
        }
        return ShenlunArticleContext(
            articleURL: article.url,
            title: article.title,
            date: article.date,
            sections: selected.sorted { $0.originalIndex < $1.originalIndex },
            fingerprint: fingerprint,
            isComplete: false
        )
    }

    static func sha256(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }
}
