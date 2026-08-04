import Foundation

/// 单候选证据评分（覆盖率 + 日期/署名证据 + 转载惩罚）。
struct SourceEvidenceScore: Equatable {
    var candidateID: String
    var coverage: Double
    var anchorHits: Int
    var totalAnchors: Int
    var hasDateEvidence: Bool
    var hasBylineEvidence: Bool
    var repostPenalty: Double
    var total: Double
}

/// 冻结的排名阈值（V2 校准用；调整必须重新跑 300 例金标集）。
struct SourceRankingThresholds: Equatable {
    var snippetOnlyConfidenceCeiling: Double = 0.55
    var minimumProbableCoverage: Double = 0.45
    var verifiedBodyCoverage: Double = 0.60
}

struct SourceEvidenceScorer {
    static let thresholds = SourceRankingThresholds()

    private static let repostSignals = [
        "转载", "转自", "来源：", "来源:", "原载于", "摘自"
    ]

    /// 对合并后的候选评分：覆盖度按全部片段（+可选正文）的并集计算。
    static func score(
        candidate: MergedSourceCandidate,
        against stem: String,
        body: String? = nil
    ) -> SourceEvidenceScore {
        let compactStem = compactText(stem)
        let anchors = anchors(from: compactStem, length: 12)
        let searchable = compactText(
            candidate.titles.joined()
                + candidate.siteNames.joined()
                + candidate.snippets.joined()
        )
        let bodyText = body.map(compactText) ?? ""
        let combined = searchable + bodyText

        let anchorHits = anchors.filter(combined.contains).count
        let coverage = Double(anchorHits) / Double(max(anchors.count, 1))
        let hasDate = candidate.publishedDateTexts.contains { !$0.isEmpty }
        let hasByline = combined.contains("作者") || combined.contains("记者") || combined.contains("撰文")

        var total = min(1, coverage + (hasDate ? 0.05 : 0) + (hasByline ? 0.05 : 0))
        let repostPenalty = repostSignals.contains(where: combined.contains) ? 0.15 : 0
        total = max(0, total - repostPenalty)

        return SourceEvidenceScore(
            candidateID: candidate.url,
            coverage: coverage,
            anchorHits: anchorHits,
            totalAnchors: anchors.count,
            hasDateEvidence: hasDate,
            hasBylineEvidence: hasByline,
            repostPenalty: repostPenalty,
            total: total
        )
    }

    static func compactText(_ text: String) -> String {
        text.replacingOccurrences(
            of: #"[^\p{Han}A-Za-z0-9]"#,
            with: "",
            options: .regularExpression
        )
    }

    static func anchors(from text: String, length: Int) -> [String] {
        guard text.count >= length else { return text.isEmpty ? [] : [text] }
        if text.count <= length * 2 {
            return [String(text.prefix(length)), String(text.suffix(length))]
        }
        let middleStart = text.index(
            text.startIndex,
            offsetBy: max(0, text.count / 2 - length / 2)
        )
        let middleEnd = text.index(middleStart, offsetBy: length)
        return [
            String(text.prefix(length)),
            String(text[middleStart..<middleEnd]),
            String(text.suffix(length))
        ]
    }
}
