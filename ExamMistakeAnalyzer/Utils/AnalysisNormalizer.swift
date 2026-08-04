import Foundation

/// 确定性文本归一化：NFKC、空白折叠、标点归一、分句、精确与近似去重。
///
/// 去重优先级（句子只保留在最高优先级字段）：
/// diagnosis evidence → decisiveDifference → solution → action → trap → optionNote。
/// 阿拉伯数字、百分比、选项字母或引号内实体不同的句子视为不同事实，永不合并。
struct AnalysisNormalizer {

    /// 字段归属（含索引，便于重建动作/选项点评字段）。
    private enum Owner: Hashable {
        case evidence
        case decisiveDifference
        case solutionKey
        case solutionSteps
        case actionAction(Int)
        case actionTrigger(Int)
        case actionCheck(Int)
        case trap
        case optionNote(Int)
    }

    static func normalize(_ value: AIAnalysisV2) -> AIAnalysisV2 {
        let candidates = collectCandidates(from: value)
        var buckets: [Owner: [String]] = [:]
        var kept: [String] = []

        for candidate in candidates {
            let canonical = normalized(candidate.text)
            guard !canonical.isEmpty else { continue }
            let isDuplicate = kept.contains { existing in
                let existingCanonical = normalized(existing)
                if existingCanonical == canonical { return true }
                if hasDifferentFacts(existingCanonical, canonical) { return false }
                return jaccardSimilarity(existingCanonical, canonical) >= 0.82
            }
            guard !isDuplicate else { continue }
            kept.append(canonical)
            buckets[candidate.owner, default: []].append(canonical)
        }

        return rebuilt(from: value, buckets: buckets)
    }

    // MARK: - 文本工具

    /// NFKC + 引号归一 + 空白折叠。
    static func normalized(_ text: String) -> String {
        var value = text.precomposedStringWithCompatibilityMapping
        let quoteReplacements: [(Character, Character)] = [
            ("“", "\""), ("”", "\""),
            ("‘", "'"), ("’", "'"),
            ("「", "\""), ("」", "\""),
            ("『", "\""), ("』", "\""),
        ]
        for (from, to) in quoteReplacements {
            value = value.replacingOccurrences(of: String(from), with: String(to))
        }
        let parts = value.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        return parts.joined(separator: " ")
    }

    /// 按中文/英文句末标点分句，去除空句。
    static func splitSentences(_ text: String) -> [String] {
        let value = normalized(text)
        guard !value.isEmpty else { return [] }
        let delimiters = CharacterSet(charactersIn: "。！？；!?;")
        var result: [String] = []
        for part in value.components(separatedBy: delimiters) {
            let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                result.append(trimmed)
            }
        }
        return result
    }

    /// 字符三元组 Jaccard 相似度（不含空白）。
    static func jaccardSimilarity(_ a: String, _ b: String) -> Double {
        let first = trigramSet(a)
        let second = trigramSet(b)
        guard !first.isEmpty, !second.isEmpty else { return 0 }
        let intersection = first.intersection(second).count
        let union = first.union(second).count
        return Double(intersection) / Double(union)
    }

    // MARK: - 私有实现

    private static func collectCandidates(from value: AIAnalysisV2) -> [(text: String, owner: Owner)] {
        var result: [(text: String, owner: Owner)] = []

        func append(_ text: String, _ owner: Owner) {
            for sentence in splitSentences(text) where !sentence.isEmpty {
                result.append((sentence, owner))
            }
        }

        for item in value.diagnosis.evidence {
            append(item, .evidence)
        }
        append(value.contrast.decisiveDifference, .decisiveDifference)
        append(value.solution.key, .solutionKey)
        for step in value.solution.steps {
            append(step, .solutionSteps)
        }
        for (index, action) in value.actions.enumerated() {
            append(action.action, .actionAction(index))
            append(action.trigger, .actionTrigger(index))
            append(action.check, .actionCheck(index))
        }
        append(value.trap, .trap)
        for (index, note) in value.optionNotes.enumerated() {
            append(note.reason, .optionNote(index))
        }
        return result
    }

    private static func rebuilt(from value: AIAnalysisV2, buckets: [Owner: [String]]) -> AIAnalysisV2 {
        func joined(_ owner: Owner) -> String {
            (buckets[owner] ?? []).joined(separator: "")
        }

        var copy = value
        copy.diagnosis.evidence = buckets[.evidence] ?? []
        copy.contrast.decisiveDifference = joined(.decisiveDifference)
        copy.solution.key = joined(.solutionKey)
        copy.solution.steps = buckets[.solutionSteps] ?? []
        for index in copy.actions.indices {
            copy.actions[index].action = joined(.actionAction(index))
            copy.actions[index].trigger = joined(.actionTrigger(index))
            copy.actions[index].check = joined(.actionCheck(index))
        }
        copy.trap = joined(.trap)
        for index in copy.optionNotes.indices {
            copy.optionNotes[index].reason = joined(.optionNote(index))
        }
        return copy
    }

    private static func trigramSet(_ text: String) -> Set<String> {
        let chars = Array(normalized(text).filter { !$0.isWhitespace })
        guard chars.count >= 3 else { return [] }
        var set = Set<String>()
        for index in 0...(chars.count - 3) {
            set.insert(String(chars[index...(index + 2)]))
        }
        return set
    }

    /// 事实令牌不同则视为不同事实：数字、百分比、选项字母、引号内实体。
    private static func hasDifferentFacts(_ a: String, _ b: String) -> Bool {
        digitTokens(a) != digitTokens(b)
            || percentTokens(a) != percentTokens(b)
            || optionLetterTokens(a) != optionLetterTokens(b)
            || quotedEntityTokens(a) != quotedEntityTokens(b)
    }

    private static func digitTokens(_ text: String) -> [String] {
        matches(in: text, pattern: "\\d+")
    }

    private static func percentTokens(_ text: String) -> [String] {
        matches(in: text, pattern: "\\d+(?:\\.\\d+)?%")
    }

    private static func optionLetterTokens(_ text: String) -> [String] {
        matches(in: text, pattern: "(?<![A-Za-z])[A-Ea-e](?![A-Za-z])")
    }

    private static func quotedEntityTokens(_ text: String) -> [String] {
        let patterns = [
            "「([^」]+)」", "『([^』]+)』", "“([^”]+)”", "‘([^’]+)’",
            "\"([^\"]+)\"", "'([^']+)'",
        ]
        var result: [String] = []
        for pattern in patterns {
            for match in matches(in: text, pattern: pattern, group: 1) {
                result.append(match)
            }
        }
        return result.sorted()
    }

    private static func matches(in text: String, pattern: String, group: Int = 0) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            guard match.numberOfRanges > group else { return nil }
            let nsRange = match.range(at: group)
            guard nsRange.location != NSNotFound, let swiftRange = Range(nsRange, in: text) else { return nil }
            return String(text[swiftRange])
        }
    }
}

extension String {
    /// 分析相关代码共用的去首尾空白（模块内共享，避免各文件重复定义）。
    var whitespaceTrimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
