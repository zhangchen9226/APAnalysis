import Foundation

/// 精确原文定位结果（UTF-16 range 供 SwiftUI/UIKit 高亮）。
struct ShenlunQuoteLocation: Equatable {
    var paragraphIndex: Int
    var range: NSRange
    var isAmbiguous: Bool
}

/// 精确连续摘录定位：只归一化换行，不删除有意义的标点；偏移按原文字符计算。
struct ShenlunQuoteLocator {

    static func locate(
        excerpt: String,
        hintedParagraphIndex: Int?,
        in paragraphs: [String]
    ) -> ShenlunQuoteLocation? {
        let target = normalizedLineEndings(excerpt)
        guard !target.isEmpty else { return nil }
        let normalizedParagraphs = paragraphs.map(normalizedLineEndings)

        // 优先命中提示段落
        if let hinted = hintedParagraphIndex, normalizedParagraphs.indices.contains(hinted) {
            if let firstRange = firstMatch(of: target, in: normalizedParagraphs[hinted]) {
                return ShenlunQuoteLocation(
                    paragraphIndex: hinted,
                    range: NSRange(firstRange, in: normalizedParagraphs[hinted]),
                    isAmbiguous: totalMatchCount(target, in: normalizedParagraphs) > 1
                )
            }
        }

        // 全文最早匹配
        for (index, paragraph) in normalizedParagraphs.enumerated() {
            if let firstRange = firstMatch(of: target, in: paragraph) {
                return ShenlunQuoteLocation(
                    paragraphIndex: index,
                    range: NSRange(firstRange, in: paragraph),
                    isAmbiguous: totalMatchCount(target, in: normalizedParagraphs) > 1
                )
            }
        }
        return nil
    }

    private static func normalizedLineEndings(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    private static func firstMatch(of target: String, in text: String) -> Range<String.Index>? {
        text.range(of: target)
    }

    private static func totalMatchCount(_ target: String, in paragraphs: [String]) -> Int {
        var count = 0
        for paragraph in paragraphs {
            var searchStart = paragraph.startIndex
            while let range = paragraph.range(of: target, range: searchStart..<paragraph.endIndex) {
                count += 1
                searchStart = range.upperBound
            }
        }
        return count
    }
}
