import Foundation

enum SourceTraceEngine {
    private static let questionBankSignals = [
        "题库", "答案解析", "参考答案", "考试资料", "培训", "文库", "论坛", "问答"
    ]
    private static let repostSignals = [
        "转载", "转自", "来源：", "来源:", "原载于", "摘自"
    ]
    private static let questionBankURLSignals = [
        "tiku", "shiti", "kaoshi", "exam", "question", "daan", "quiz"
    ]

    static func isCloze(
        stem: String,
        options: [String],
        aiSubtype: QuestionSubtype?
    ) -> Bool {
        let hasInstruction = [
            "依次填入", "填入画横线", "填入划横线", "填入空缺", "最恰当的一项"
        ].contains(where: stem.contains)
        let hasBlank = [
            "____", "——", "画横线", "划横线", "空缺"
        ].contains(where: stem.contains)
        let compactOptions = options
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let optionsLookLikeWords = compactOptions.count >= 3
            && compactOptions.allSatisfy { $0.count <= 32 }

        if aiSubtype == .other { return false }
        if aiSubtype == .cloze {
            return optionsLookLikeWords && (hasInstruction || hasBlank)
        }
        return hasInstruction && hasBlank && optionsLookLikeWords
    }

    /// 生成确定性查询序列（与 `SourceTracingService` 预算一致，最多 3 条）。
    static func queries(for stem: String, correctOption: String? = nil) -> [String] {
        var result: [String] = [SourceQueryBuilder.primaryQuery(stem: stem, correctOption: correctOption)]
        if let secondary = SourceQueryBuilder.secondaryQuery(stem: stem, correctOption: correctOption)
            ?? SourceQueryBuilder.shortAnchorQuery(stem: stem, correctOption: correctOption) {
            result.append(secondary)
        }
        if let boost = SourceQueryBuilder.mediaBoostQuery(stem: stem, correctOption: correctOption) {
            result.append(boost)
        } else if let site = SourceQueryBuilder.mediaSiteQuery(stem: stem, correctOption: correctOption) {
            result.append(site)
        }
        var seen = Set<String>()
        return result
            .filter { seen.insert($0).inserted }
            .prefix(SourceTracingService.maxSearchQueries)
            .map { $0 }
    }

    static func normalizedURL(_ raw: String) -> String? {
        SourceCandidateMerger.normalizedURL(raw)
    }

    static func rank(
        _ candidates: [SourceCandidate],
        against stem: String
    ) -> [SourceCandidate] {
        let merged = SourceCandidateMerger.merge(candidates)
            .filter { merged in
                let searchable = merged.titles.joined()
                    + merged.siteNames.joined()
                    + merged.snippets.joined()
                return !questionBankSignals.contains(where: searchable.contains)
                    && !isQuestionBankURL(merged.url)
            }

        return merged.compactMap { merged in
            let score = SourceEvidenceScorer.score(candidate: merged, against: stem)
            guard score.coverage > 0 else { return nil }
            var representative = SourceCandidate(
                title: merged.titles.first ?? "",
                url: merged.url,
                siteName: merged.siteNames.first ?? "",
                snippet: merged.snippets.joined(separator: " "),
                publishedAtText: merged.publishedDateTexts.first ?? "",
                score: score.total
            )
            if score.repostPenalty > 0 {
                representative.exclusionReason = "页面标明转载或其他来源"
            }
            if !merged.conflicts.isEmpty {
                representative.exclusionReason = merged.conflicts.joined(separator: "、")
            }
            return representative
        }
        .sorted {
            if $0.exclusionReason.isEmpty != $1.exclusionReason.isEmpty {
                return $0.exclusionReason.isEmpty
            }
            if $0.score != $1.score {
                return $0.score > $1.score
            }
            if $0.publishedAtText != $1.publishedAtText {
                if $0.publishedAtText.isEmpty { return false }
                if $1.publishedAtText.isEmpty { return true }
                return $0.publishedAtText < $1.publishedAtText
            }
            return $0.url < $1.url
        }
    }

    static func validatedResult(
        assessment: SourceAssessment,
        candidates: [SourceCandidate]
    ) -> SourceTraceResult {
        // V1 只有搜索摘要，没有正文证据：绝不“摘要即确认”。
        // 只有 V2 正文证据（Task 14）才能写回 legacy .confirmed 投影。
        let normalizedSelectedURL = normalizedURL(assessment.selectedURL)
        let selected = candidates.first {
            normalizedURL($0.url) == normalizedSelectedURL
        }
        var evidence = "较可能来源（仍缺正文/闭链证据）："
            + assessmentEvidence(assessment)
        if let selected {
            evidence = "较可能来源（仍缺正文/闭链证据）：\(selected.title)\n"
                + assessmentEvidence(assessment)
        }
        return SourceTraceResult(
            status: .unconfirmed,
            sourceTitle: selected?.title ?? "",
            sourceURL: selected?.url ?? "",
            sourceSiteName: selected?.siteName ?? "",
            sourcePublishedAtText: selected?.publishedAtText ?? "",
            confidence: max(0, min(assessment.confidence, SourceEvidenceScorer.thresholds.snippetOnlyConfidenceCeiling)),
            evidence: evidence,
            candidates: candidates,
            checkedAt: .now
        )
    }

    private static func assessmentEvidence(_ assessment: SourceAssessment) -> String {
        [
            assessment.evidence,
            assessment.rejectionSummary.isEmpty ? "" : "排除说明：\(assessment.rejectionSummary)"
        ]
        .filter { !$0.isEmpty }
        .joined(separator: "\n")
    }

    private static func isQuestionBankURL(_ rawURL: String) -> Bool {
        guard let components = URLComponents(string: rawURL) else { return false }
        let searchable = [components.host ?? "", components.path]
            .joined(separator: "/")
            .lowercased()
        let tokens = searchable
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        return tokens.contains(where: questionBankURLSignals.contains)
    }

}
