import Foundation

/// 题干归一化与自适应查询轮次（目标平均搜索调用 ≤ 1.5 次/题）。
struct SourceQueryBuilder {

    /// OCR 归一化：NFKC、空白折叠、重复下划线/破折号统一为空白标记；不改写有意义的中文。
    static func normalizedText(_ text: String) -> String {
        var value = text.precomposedStringWithCompatibilityMapping
        value = value.replacingOccurrences(
            of: #"_+"#,
            with: " ____ ",
            options: .regularExpression
        )
        value = value.replacingOccurrences(
            of: #"[-—]{2,}"#,
            with: " ____ ",
            options: .regularExpression
        )
        let parts = value.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        return parts.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 高信息量片段：避开空白区；已知正确选项时生成“还原片段”。
    static func fragments(from stem: String, correctOption: String? = nil) -> [String] {
        let text = normalizedText(stem)
        var results: [String] = []

        for sentence in text.components(separatedBy: CharacterSet(charactersIn: "。！？；\n")) {
            let trimmed = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if trimmed.contains("____") {
                // 按空白把句子切成多段，逐段提取高信息量片段
                let segments = trimmed.components(separatedBy: "____")
                for segment in segments {
                    let clean = stripInstruction(
                        segment.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
                    )
                    if clean.count >= 8 { results.append(clean) }
                }
                if let correctOption, !correctOption.isEmpty {
                    let restored = trimmed.replacingOccurrences(of: "____", with: correctOption)
                    let cleanRestored = stripInstruction(restored)
                    if cleanRestored.count >= 12 { results.append(cleanRestored) }
                }
            } else {
                let cleaned = stripInstruction(trimmed)
                if cleaned.count >= 18 { results.append(cleaned) }
            }
        }

        var seen = Set<String>()
        return results
            .filter { seen.insert($0).inserted }
            .prefix(4)
            .map { $0 }
    }

    /// 第一轮：最可能的精确查询。
    static func primaryQuery(stem: String, correctOption: String? = nil) -> String {
        let fragment = fragments(from: stem, correctOption: correctOption).first
            ?? stripInstruction(normalizedText(stem))
        return "\"\(fragment)\""
    }

    /// 第二轮：恢复片段/稀有词查询；若页面暴露来源名，附加来源限定。
    static func secondaryQuery(
        stem: String,
        correctOption: String? = nil,
        sourceName: String? = nil
    ) -> String? {
        let all = fragments(from: stem, correctOption: correctOption)
        guard all.count > 1 else { return nil }
        let second = all[1]
        if let sourceName, !sourceName.isEmpty {
            return "\"\(second)\" \(sourceName)"
        }
        return "\"\(second)\""
    }

    /// 页面/摘要暴露来源名后的归因查询。
    static func attributedSourceQuery(stem: String, sourceName: String) -> String? {
        guard let fragment = fragments(from: stem).first, !sourceName.isEmpty else { return nil }
        return "\"\(fragment)\" \(sourceName)"
    }

    /// 去掉“依次填入……”等题干指令前缀。
    static func stripInstruction(_ text: String) -> String {
        let patterns = [
            #"^依次填入[^：:。]*[：:]?"#,
            #"^填入(?:画|划)?横线[^：:。]*[：:]?"#,
            #"^请选择(?:最恰当的|合适的)?[^：:。]*[：:]?"#,
        ]
        var value = text
        for pattern in patterns {
            value = value.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
