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

    /// 单题搜索上限：精确主查询 + 至多两轮补搜。
    static let maxSearchQueries = 3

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
        aiSubtype: QuestionSubtype?,
        correctOption: String? = nil
    ) async throws -> SourceTraceResult {
        guard SourceTraceEngine.isCloze(
            stem: stem,
            options: options,
            aiSubtype: aiSubtype
        ) else {
            return SourceTraceResult(status: .notApplicable, checkedAt: .now)
        }

        // 第一轮：精确主查询（含负向词）；失败直接传播（此时无任何可用结果）
        let primary = SourceQueryBuilder.primaryQuery(stem: stem, correctOption: correctOption)
        var candidates: [SourceCandidate] = []
        var queryRuns: [String] = [primary]
        candidates.append(contentsOf: try await search(primary))

        // 覆盖不足时第二轮：次片段 → 短锚点
        if bestCoverage(of: candidates, against: stem) < SourceEvidenceScorer.thresholds.minimumProbableCoverage,
           queryRuns.count < Self.maxSearchQueries {
            let secondary = SourceQueryBuilder.secondaryQuery(stem: stem, correctOption: correctOption)
                ?? SourceQueryBuilder.shortAnchorQuery(stem: stem, correctOption: correctOption)
            if let secondary, !queryRuns.contains(secondary) {
                queryRuns.append(secondary)
                if let more = try? await search(secondary) {
                    candidates.append(contentsOf: more)
                }
            }
        }

        // 第三轮：归因来源名 → 媒体加权 → 主流域 site:
        if queryRuns.count < Self.maxSearchQueries,
           bestCoverage(of: candidates, against: stem) < SourceEvidenceScorer.thresholds.minimumProbableCoverage {
            let third: String?
            if let sourceName = detectedSourceName(in: candidates),
               let attributed = SourceQueryBuilder.attributedSourceQuery(
                stem: stem,
                sourceName: sourceName,
                correctOption: correctOption
               ) {
                third = attributed
            } else if let boost = SourceQueryBuilder.mediaBoostQuery(
                stem: stem,
                correctOption: correctOption
            ) {
                third = boost
            } else {
                third = SourceQueryBuilder.mediaSiteQuery(stem: stem, correctOption: correctOption)
            }
            if let third, !queryRuns.contains(third) {
                queryRuns.append(third)
                if let more = try? await search(third) {
                    candidates.append(contentsOf: more)
                }
            }
        } else if queryRuns.count < Self.maxSearchQueries,
                  let sourceName = detectedSourceName(in: candidates),
                  let attributed = SourceQueryBuilder.attributedSourceQuery(
                    stem: stem,
                    sourceName: sourceName,
                    correctOption: correctOption
                  ),
                  !queryRuns.contains(attributed) {
            // 覆盖已够时仍做一轮归因：snippet 暴露“来源：X”有助于上溯首发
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

    private func bestCoverage(of candidates: [SourceCandidate], against stem: String) -> Double {
        let merged = SourceCandidateMerger.merge(candidates)
        return merged
            .map { SourceEvidenceScorer.score(candidate: $0, against: stem).coverage }
            .max() ?? 0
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
