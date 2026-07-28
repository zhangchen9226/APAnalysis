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
    private static let trackingQueryNames = [
        "utm_source", "utm_medium", "utm_campaign", "utm_term", "utm_content",
        "spm", "from", "source"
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

    static func queries(for stem: String) -> [String] {
        let withoutInstruction = stem.replacingOccurrences(
            of: #"^\s*\d+[\.、]\s*|依次填入[^：:。]*[：:]?|填入(?:画|划)?横线[^：:。]*[：:]?|_{2,}|-{2,}"#,
            with: " ",
            options: .regularExpression
        )
        let cleaned = withoutInstruction
            .replacingOccurrences(of: #"\s+"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let sentences = cleaned
            .components(separatedBy: CharacterSet(charactersIn: "。！？；\n"))
            .map { trimPunctuation($0) }
            .filter { $0.count >= 18 }

        var passages = sentences.flatMap { sentence -> [String] in
            guard sentence.count > 35 else { return [sentence] }
            return [String(sentence.prefix(35)), String(sentence.suffix(35))]
        }
        if passages.isEmpty {
            let fallback = trimPunctuation(cleaned)
            if fallback.count >= 18 {
                passages = fallback.count > 35
                    ? [String(fallback.prefix(35)), String(fallback.suffix(35))]
                    : [fallback]
            }
        }

        var seen = Set<String>()
        return passages
            .filter { seen.insert($0).inserted }
            .prefix(3)
            .map { "\"\($0)\"" }
    }

    static func normalizedURL(_ raw: String) -> String? {
        guard var components = URLComponents(string: raw),
              let scheme = components.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              components.host != nil else {
            return nil
        }
        components.scheme = scheme
        components.fragment = nil
        components.queryItems = components.queryItems?.filter {
            !trackingQueryNames.contains($0.name.lowercased())
        }
        if components.queryItems?.isEmpty == true {
            components.queryItems = nil
        }
        return components.url?.absoluteString
    }

    static func rank(
        _ candidates: [SourceCandidate],
        against stem: String
    ) -> [SourceCandidate] {
        let passages = matchingPassages(for: stem)
        let compactStem = compactText(stem)
        var seen = Set<String>()

        return candidates.compactMap { input -> SourceCandidate? in
            guard let url = normalizedURL(input.url), seen.insert(url).inserted else {
                return nil
            }
            let searchable = input.title + input.siteName + input.snippet
            guard !questionBankSignals.contains(where: searchable.contains),
                  !isQuestionBankURL(url) else {
                return nil
            }

            var candidate = input
            candidate.url = url
            candidate.score = relevanceScore(
                searchable: searchable,
                compactStem: compactStem,
                passages: passages
            )
            if repostSignals.contains(where: searchable.contains) {
                candidate.exclusionReason = "页面标明转载或其他来源"
                candidate.score = min(candidate.score, 0.4)
            }
            return candidate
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
        let normalizedSelectedURL = normalizedURL(assessment.selectedURL)
        let selected = candidates.first {
            normalizedURL($0.url) == normalizedSelectedURL
        }
        guard assessment.confirmed,
              !assessment.hasSourceChainGap,
              assessment.confidence >= 0.75,
              let selected,
              selected.exclusionReason.isEmpty,
              selected.score >= 0.55 else {
            return SourceTraceResult(
                status: .unconfirmed,
                confidence: max(0, min(assessment.confidence, 1)),
                evidence: assessmentEvidence(assessment),
                candidates: candidates,
                checkedAt: .now
            )
        }

        return SourceTraceResult(
            status: .confirmed,
            sourceTitle: selected.title,
            sourceURL: selected.url,
            sourceSiteName: selected.siteName,
            sourcePublishedAtText: selected.publishedAtText,
            confidence: max(0, min(assessment.confidence, 1)),
            evidence: assessmentEvidence(assessment),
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

    private static func matchingPassages(for stem: String) -> [String] {
        let queryPassages = queries(for: stem).map {
            $0.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        }
        if !queryPassages.isEmpty {
            return queryPassages
        }

        let compact = compactText(stem)
        guard compact.count >= 12 else { return compact.isEmpty ? [] : [compact] }
        if compact.count <= 24 { return [compact] }
        return [String(compact.prefix(24)), String(compact.suffix(24))]
    }

    private static func relevanceScore(
        searchable: String,
        compactStem: String,
        passages: [String]
    ) -> Double {
        let compactSearchable = compactText(searchable)
        let passageHits = passages.filter {
            compactSearchable.contains(compactText($0))
        }.count
        let passageScore = Double(passageHits) / Double(max(passages.count, 1))

        let anchors = anchors(from: compactStem, length: 12)
        let anchorHits = anchors.filter(compactSearchable.contains).count
        let anchorScore = Double(anchorHits) / Double(max(anchors.count, 1))

        return min(1, passageScore * 0.65 + anchorScore * 0.35)
    }

    private static func anchors(from text: String, length: Int) -> [String] {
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

    private static func compactText(_ text: String) -> String {
        text.replacingOccurrences(
            of: #"[^\p{Han}A-Za-z0-9]"#,
            with: "",
            options: .regularExpression
        )
    }

    private static func trimPunctuation(_ text: String) -> String {
        text.trimmingCharacters(
            in: .whitespacesAndNewlines.union(.punctuationCharacters)
        )
    }
}
