import Foundation

/// 一次搜索命中的候选（携带提供方与查询 ID 以便合并保留证据归属）。
struct CandidateHit: Equatable {
    var candidate: SourceCandidate
    var provider: String
    var queryID: String

    init(candidate: SourceCandidate, provider: String = "", queryID: String = "") {
        self.candidate = candidate
        self.provider = provider
        self.queryID = queryID
    }
}

/// 合并后的候选：相同归一化 URL 保留全部信息，覆盖度按片段并集计算。
struct MergedSourceCandidate: Equatable {
    var url: String
    var titles: [String]
    var snippets: [String]
    var providers: [String]
    var queryIDs: [String]
    var siteNames: [String]
    var publishedDateTexts: [String]
    /// 提供方 → 最佳（最小）命中序号（1 起）。
    var bestProviderRanks: [String: Int]
    var conflicts: [String]
}

struct SourceCandidateMerger {
    /// 保守 URL 归一化：只删白名单追踪参数（utm_*、spm、ref、share_token），
    /// 不删功能性 source/from；小写 scheme/host、去 fragment 与默认端口。
    static func normalizedURL(_ raw: String) -> String? {
        guard var components = URLComponents(string: raw),
              let scheme = components.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              components.host != nil else {
            return nil
        }
        components.scheme = scheme
        components.host = components.host?.lowercased()
        if let port = components.port, isDefaultPort(port, for: scheme) {
            components.port = nil
        }
        components.fragment = nil
        if let items = components.queryItems {
            let kept = items.filter { item in
                let name = item.name.lowercased()
                if name.hasPrefix("utm_") { return false }
                return !["spm", "ref", "share_token"].contains(name)
            }
            components.queryItems = kept.isEmpty ? nil : kept
        }
        return components.url?.absoluteString
    }

    /// 合并相同归一化 URL 的候选（不是先到先得；冲突保留为显式数组）。
    static func merge(_ hits: [CandidateHit]) -> [MergedSourceCandidate] {
        var groups: [String: [CandidateHit]] = [:]
        for hit in hits {
            guard let url = normalizedURL(hit.candidate.url) else { continue }
            groups[url, default: []].append(hit)
        }
        return groups
            .map { url, group in makeMerged(url: url, hits: group) }
            .sorted { $0.url < $1.url }
    }

    static func merge(_ candidates: [SourceCandidate]) -> [MergedSourceCandidate] {
        merge(candidates.map { CandidateHit(candidate: $0) })
    }

    // MARK: - 私有

    private static func makeMerged(url: String, hits: [CandidateHit]) -> MergedSourceCandidate {
        var merged = MergedSourceCandidate(
            url: url,
            titles: [],
            snippets: [],
            providers: [],
            queryIDs: [],
            siteNames: [],
            publishedDateTexts: [],
            bestProviderRanks: [:],
            conflicts: []
        )
        var titleSet = Set<String>()
        var siteSet = Set<String>()
        var snippetSet = Set<String>()
        var dateSet = Set<String>()

        for (index, hit) in hits.enumerated() {
            let candidate = hit.candidate
            if !candidate.title.isEmpty, titleSet.insert(candidate.title).inserted {
                merged.titles.append(candidate.title)
            }
            if !candidate.siteName.isEmpty, siteSet.insert(candidate.siteName).inserted {
                merged.siteNames.append(candidate.siteName)
            }
            if !candidate.snippet.isEmpty, snippetSet.insert(candidate.snippet).inserted {
                merged.snippets.append(candidate.snippet)
            }
            if !candidate.publishedAtText.isEmpty, dateSet.insert(candidate.publishedAtText).inserted {
                merged.publishedDateTexts.append(candidate.publishedAtText)
            }
            if !hit.provider.isEmpty, !merged.providers.contains(hit.provider) {
                merged.providers.append(hit.provider)
            }
            if !hit.queryID.isEmpty, !merged.queryIDs.contains(hit.queryID) {
                merged.queryIDs.append(hit.queryID)
            }
            if !hit.provider.isEmpty {
                let rank = index + 1
                merged.bestProviderRanks[hit.provider] = min(
                    merged.bestProviderRanks[hit.provider] ?? rank,
                    rank
                )
            }
        }
        if merged.titles.count > 1 { merged.conflicts.append("标题不一致") }
        if merged.publishedDateTexts.count > 1 { merged.conflicts.append("日期不一致") }
        return merged
    }

    private static func isDefaultPort(_ port: Int, for scheme: String) -> Bool {
        switch scheme {
        case "http": port == 80
        case "https": port == 443
        default: false
        }
    }
}
