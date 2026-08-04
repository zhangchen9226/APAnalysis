import Foundation

/// 申论素材文本归一化与相似度（字符 bigram Jaccard + 事实阻断）。
struct ShenlunMaterialNormalizer {

    /// NFKC + 空白折叠 + 引号归一（不改写有意义的中文）。
    static func normalizedText(_ text: String) -> String {
        var value = text.precomposedStringWithCompatibilityMapping
        let replacements: [(Character, Character)] = [
            ("“", "\""), ("”", "\""), ("‘", "'"), ("’", "'"),
            ("「", "\""), ("」", "\""), ("『", "\""), ("』", "\""),
        ]
        for (from, to) in replacements {
            value = value.replacingOccurrences(of: String(from), with: String(to))
        }
        return value
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
            .joined(separator: " ")
    }

    /// 字符 bigram Jaccard 相似度。
    static func similarity(_ a: String, _ b: String) -> Double {
        let first = bigramSet(a)
        let second = bigramSet(b)
        guard !first.isEmpty, !second.isEmpty else { return 0 }
        return Double(first.intersection(second).count) / Double(first.union(second).count)
    }

    /// 事实阻断：数字、百分比、引号内实体或“不”字对立面不同则不可合并。
    static func hasFactualDifference(_ a: String, _ b: String) -> Bool {
        if digitTokens(a) != digitTokens(b) { return true }
        if percentTokens(a) != percentTokens(b) { return true }
        if quotedEntityTokens(a) != quotedEntityTokens(b) { return true }
        if a.contains("不") != b.contains("不") { return true }
        return false
    }

    private static func bigramSet(_ text: String) -> Set<String> {
        let chars = Array(normalizedText(text).filter { !$0.isWhitespace })
        guard chars.count >= 2 else { return [] }
        var set = Set<String>()
        for index in 0...(chars.count - 2) {
            set.insert(String(chars[index...(index + 1)]))
        }
        return set
    }

    private static func digitTokens(_ text: String) -> [String] {
        matches(in: text, pattern: "\\d+")
    }

    private static func percentTokens(_ text: String) -> [String] {
        matches(in: text, pattern: "\\d+(?:\\.\\d+)?%")
    }

    private static func quotedEntityTokens(_ text: String) -> [String] {
        var result: [String] = []
        for pattern in ["「([^」]+)」", "『([^』]+)』", "“([^”]+)”", "‘([^’]+)’"] {
            result.append(contentsOf: matches(in: text, pattern: pattern, group: 1))
        }
        return result.sorted()
    }

    private static func matches(in text: String, pattern: String, group: Int = 0) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            guard match.numberOfRanges > group else { return nil }
            let nsRange = match.range(at: group)
            guard nsRange.location != NSNotFound, let swiftRange = Range(nsRange, in: text) else {
                return nil
            }
            return String(text[swiftRange])
        }
    }
}
