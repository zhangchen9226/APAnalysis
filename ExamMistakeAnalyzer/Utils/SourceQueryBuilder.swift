import Foundation

/// 题干归一化与自适应查询轮次（目标平均搜索调用 ≤ 1.5 次/题，单题最多 3 次）。
///
/// 查询形态：
/// 1. 精确引号片段 + 题库负向词
/// 2. 次片段 / 短锚点 + 负向词
/// 3. 归因来源名，或媒体加权 / site: 补搜
struct SourceQueryBuilder {

    /// 题库/培训聚合站负向词，降低噪声召回（百度 `-词` 语法）。
    static let exclusionTerms = [
        "题库", "华图", "中公", "粉笔", "公考", "试题", "答案"
    ]

    /// 公考言语材料常见首发域（site: 单域补搜）。
    static let preferredMediaSites = [
        "people.com.cn",
        "xinhuanet.com",
        "news.cn",
        "gmw.cn",
        "qstheory.cn",
        "cctv.com",
        "gov.cn"
    ]

    /// 媒体名软加权（OR，避免 AND 全命中）。
    static let mediaBoostTerms = [
        "人民日报", "新华社", "新华网", "光明日报", "光明网", "求是", "央视"
    ]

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

    /// 12–16 字短锚点：OCR 略偏时仍可能命中原文；优先与主片段区分。
    static func shortAnchors(from stem: String, correctOption: String? = nil) -> [String] {
        let all = fragments(from: stem, correctOption: correctOption)
        var results: [String] = []
        var seen = Set<String>()

        for fragment in all {
            let compact = compactSearchable(fragment)
            guard compact.count >= 12 else { continue }
            let window = min(16, max(12, compact.count >= 24 ? 14 : min(16, compact.count)))
            let anchor = preferredWindow(compact, length: window)
            guard anchor.count >= 12, seen.insert(anchor).inserted else { continue }
            results.append(anchor)
            if results.count >= 3 { break }
        }
        return results
    }

    /// 第一轮：最可能的精确查询 + 题库负向词。
    static func primaryQuery(stem: String, correctOption: String? = nil) -> String {
        let fragment = fragments(from: stem, correctOption: correctOption).first
            ?? stripInstruction(normalizedText(stem))
        return decorate(quoted: fragment)
    }

    /// 第二轮：次片段查询；若页面暴露来源名，附加来源限定。
    static func secondaryQuery(
        stem: String,
        correctOption: String? = nil,
        sourceName: String? = nil
    ) -> String? {
        let all = fragments(from: stem, correctOption: correctOption)
        guard all.count > 1 else { return nil }
        let second = all[1]
        if let sourceName, !sourceName.isEmpty {
            return decorate(quoted: second, extra: sourceName)
        }
        return decorate(quoted: second)
    }

    /// 短锚点查询：主片段过长或次片段不可用时，用 12–16 字提高召回。
    static func shortAnchorQuery(stem: String, correctOption: String? = nil) -> String? {
        let primaryFragment = fragments(from: stem, correctOption: correctOption).first
            ?? stripInstruction(normalizedText(stem))
        let primaryCompact = compactSearchable(primaryFragment)
        guard let anchor = shortAnchors(from: stem, correctOption: correctOption).first else {
            return nil
        }
        // 与主查询几乎相同则不浪费一轮
        if anchor == primaryCompact { return nil }
        if primaryCompact.count <= 20, primaryCompact.hasPrefix(anchor) || anchor.hasPrefix(primaryCompact) {
            return nil
        }
        // 主片段不够长时短锚点收益有限
        if primaryCompact.count < 22, primaryCompact.contains(anchor) {
            return nil
        }
        return decorate(quoted: anchor)
    }

    /// 页面/摘要暴露来源名后的归因查询。
    static func attributedSourceQuery(stem: String, sourceName: String, correctOption: String? = nil) -> String? {
        guard !sourceName.isEmpty else { return nil }
        let fragment = shortAnchors(from: stem, correctOption: correctOption).first
            ?? fragments(from: stem, correctOption: correctOption).first
        guard let fragment else { return nil }
        return decorate(quoted: fragment, extra: sourceName)
    }

    /// 媒体名加权补搜（单次覆盖多家党媒/央媒，不额外烧 site 轮次）。
    static func mediaBoostQuery(stem: String, correctOption: String? = nil) -> String? {
        let fragment = shortAnchors(from: stem, correctOption: correctOption).first
            ?? fragments(from: stem, correctOption: correctOption).first
        guard let fragment, !fragment.isEmpty else { return nil }
        let mediaClause = mediaBoostTerms.joined(separator: " OR ")
        return decorate(quoted: fragment, extra: "(\(mediaClause))")
    }

    /// 单域 site: 补搜；默认人民网，可指定 host。
    static func mediaSiteQuery(
        stem: String,
        correctOption: String? = nil,
        siteHost: String? = nil
    ) -> String? {
        let host = siteHost ?? preferredMediaSites.first
        guard let host, !host.isEmpty else { return nil }
        let fragment = shortAnchors(from: stem, correctOption: correctOption).first
            ?? fragments(from: stem, correctOption: correctOption).first
        guard let fragment, !fragment.isEmpty else { return nil }
        return decorate(quoted: fragment, extra: "site:\(host)")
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

    // MARK: - Internals

    /// 引号片段 + 可选附加约束 + 统一负向词。
    static func decorate(quoted fragment: String, extra: String? = nil) -> String {
        var parts = ["\"\(fragment)\""]
        if let extra, !extra.isEmpty {
            parts.append(extra)
        }
        parts.append(exclusionSuffix())
        return parts.joined(separator: " ")
    }

    static func exclusionSuffix() -> String {
        exclusionTerms.map { "-\($0)" }.joined(separator: " ")
    }

    /// 仅保留汉字/字母/数字，便于取短窗与比较。
    static func compactSearchable(_ text: String) -> String {
        text.replacingOccurrences(
            of: #"[^\p{Han}A-Za-z0-9]"#,
            with: "",
            options: .regularExpression
        )
    }

    /// 避开过泛句首（随着/近年来/在…），取更有区分度的窗口。
    private static func preferredWindow(_ compact: String, length: Int) -> String {
        guard compact.count > length else { return compact }
        let weakPrefixes = ["随着", "近年来", "近些年", "在新", "为了", "通过", "对于", "关于"]
        var startOffset = 0
        for prefix in weakPrefixes where compact.hasPrefix(prefix) {
            startOffset = max(startOffset, prefix.count)
        }
        // 仍超长时略向中段偏移，避开套话开头
        if compact.count >= length + 8, startOffset == 0 {
            startOffset = min(4, compact.count - length)
        }
        if startOffset + length > compact.count {
            startOffset = compact.count - length
        }
        let start = compact.index(compact.startIndex, offsetBy: startOffset)
        let end = compact.index(start, offsetBy: length)
        return String(compact[start..<end])
    }
}
