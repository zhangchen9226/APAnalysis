import Foundation

enum SourceTracingError: LocalizedError {
    case assessmentFailed([SourceCandidate])

    var errorDescription: String? {
        switch self {
        case .assessmentFailed:
            return "已找到候选网页，但 AI 核验失败，请稍后重试。"
        }
    }
}

final class SourceTracingService {
    typealias Search = (String) async throws -> [SourceCandidate]
    typealias Assess = (String, [SourceCandidate]) async throws -> SourceAssessment

    private let search: Search
    private let assess: Assess

    init(search: @escaping Search, assess: @escaping Assess) {
        self.search = search
        self.assess = assess
    }

    convenience init(searchService: BaiduWebSearchService, deepSeekService: DeepSeekService) {
        self.init(
            search: { try await searchService.search(query: $0) },
            assess: { try await deepSeekService.assessSource(stem: $0, candidates: $1) }
        )
    }

    func trace(
        stem: String,
        options: [String],
        aiSubtype: QuestionSubtype?
    ) async throws -> SourceTraceResult {
        guard SourceTraceEngine.isCloze(
            stem: stem,
            options: options,
            aiSubtype: aiSubtype
        ) else {
            return SourceTraceResult(status: .notApplicable, checkedAt: .now)
        }

        // 第一轮：精确主查询；失败直接传播（此时无任何可用结果）
        let primary = SourceQueryBuilder.primaryQuery(stem: stem)
        var candidates: [SourceCandidate] = []
        var queryRuns: [String] = [primary]
        candidates.append(contentsOf: try await search(primary))

        // 覆盖不足时第二轮（恢复/稀有词查询；失败不丢弃已有结果）
        let merged = SourceCandidateMerger.merge(candidates)
        let bestCoverage = merged
            .map { SourceEvidenceScorer.score(candidate: $0, against: stem).coverage }
            .max() ?? 0
        if bestCoverage < SourceEvidenceScorer.thresholds.minimumProbableCoverage,
           let secondary = SourceQueryBuilder.secondaryQuery(stem: stem) {
            queryRuns.append(secondary)
            if let more = try? await search(secondary) {
                candidates.append(contentsOf: more)
            }
        }

        // 页面/摘要暴露来源名后的归因查询
        if queryRuns.count < 3,
           let sourceName = detectedSourceName(in: candidates),
           let attributed = SourceQueryBuilder.attributedSourceQuery(stem: stem, sourceName: sourceName) {
            queryRuns.append(attributed)
            if let more = try? await search(attributed) {
                candidates.append(contentsOf: more)
            }
        }

        let ranked = SourceTraceEngine.rank(candidates, against: stem)
        guard !ranked.isEmpty else {
            return SourceTraceResult(
                status: .unconfirmed,
                evidence: "未检索到可核验的非题库网页。",
                checkedAt: .now
            )
        }

        let assessmentCandidates = Array(ranked.prefix(5))
        do {
            let assessment = try await assess(stem, assessmentCandidates)
            return SourceTraceEngine.validatedResult(
                assessment: assessment,
                candidates: assessmentCandidates
            )
        } catch {
            throw SourceTracingError.assessmentFailed(assessmentCandidates)
        }
    }

    /// 从摘要/站点名提取“来源：X / 转自 X”。
    private func detectedSourceName(in candidates: [SourceCandidate]) -> String? {
        for candidate in candidates {
            let text = candidate.snippet + " " + candidate.siteName
            if let name = firstCapture(text, pattern: #"来源[：:]?\s*([\p{Han}A-Za-z0-9]{2,20})"#) {
                return name
            }
            if let name = firstCapture(text, pattern: #"转自\s*([\p{Han}A-Za-z0-9]{2,20})"#) {
                return name
            }
        }
        return nil
    }

    private func firstCapture(_ text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              match.numberOfRanges > 1 else {
            return nil
        }
        let nsRange = match.range(at: 1)
        guard nsRange.location != NSNotFound, let swiftRange = Range(nsRange, in: text) else {
            return nil
        }
        return String(text[swiftRange])
    }
}
