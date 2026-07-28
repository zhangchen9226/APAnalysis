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

        let queries = Array(SourceTraceEngine.queries(for: stem).prefix(3))
        var candidates: [SourceCandidate] = []
        for query in queries {
            candidates.append(contentsOf: try await search(query))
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
}
