import Foundation
import CryptoKit

enum QuestionSubtype: String, Codable {
    case cloze
    case other
}

enum SourceTraceStatus: String, Codable {
    case notApplicable
    case pending
    case tracing
    case confirmed
    case unconfirmed
    case missingConfiguration
    case failed
}

struct SourceCandidate: Codable, Equatable, Identifiable {
    var id: String { url }

    var title: String
    var url: String
    var siteName: String
    var snippet: String
    var publishedAtText: String
    var score: Double
    var exclusionReason: String

    init(
        title: String,
        url: String,
        siteName: String,
        snippet: String,
        publishedAtText: String,
        score: Double = 0,
        exclusionReason: String = ""
    ) {
        self.title = title
        self.url = url
        self.siteName = siteName
        self.snippet = snippet
        self.publishedAtText = publishedAtText
        self.score = score
        self.exclusionReason = exclusionReason
    }
}

struct SourceAssessment: Codable, Equatable {
    var confirmed: Bool
    var selectedURL: String
    var confidence: Double
    var evidence: String
    var rejectionSummary: String
    var hasSourceChainGap: Bool
}

struct SourceTraceResult: Codable, Equatable {
    var status: SourceTraceStatus
    var sourceTitle: String
    var sourceURL: String
    var sourceSiteName: String
    var sourcePublishedAtText: String
    var confidence: Double
    var evidence: String
    var candidates: [SourceCandidate]
    var checkedAt: Date?

    init(
        status: SourceTraceStatus,
        sourceTitle: String = "",
        sourceURL: String = "",
        sourceSiteName: String = "",
        sourcePublishedAtText: String = "",
        confidence: Double = 0,
        evidence: String = "",
        candidates: [SourceCandidate] = [],
        checkedAt: Date? = nil
    ) {
        self.status = status
        self.sourceTitle = sourceTitle
        self.sourceURL = sourceURL
        self.sourceSiteName = sourceSiteName
        self.sourcePublishedAtText = sourcePublishedAtText
        self.confidence = confidence
        self.evidence = evidence
        self.candidates = candidates
        self.checkedAt = checkedAt
    }
}

// MARK: - 溯源 V2 合同

/// V2 证据终态（与 V1 的 SourceTraceStatus 独立）。
enum SourceTraceResolution: String, Codable, CaseIterable, Equatable {
    case verifiedSource
    case probableSource
    case unresolved
    case notFound
    case accessRestricted
}

/// 候选网页抓取状态。
enum CandidateFetchStatus: String, Codable, Equatable {
    case notFetched
    case succeeded
    case failed
    case skipped
    case blocked
}

/// 证据族类型。
enum TraceEvidenceKind: String, Codable, Equatable {
    case canonical
    case redirect
    case byline
    case publishedDate
    case bodyMatch
    case repost
    case sourceHint
    case siteAuthority
}

/// 单条证据（摘录 ≤ 160 字符）。
struct TraceEvidence: Codable, Equatable {
    var kind: TraceEvidenceKind
    var excerpt: String
    var pageID: String
}

/// 一次搜索运行的证据（不含题干原文）。
struct SearchRunEvidence: Codable, Equatable {
    var query: String
    var queryHash: String? = nil
    var provider: String
    var requestID: String
    var candidateIDs: [String]
    var status: String
}

/// 候选网页证据：只保存元数据、锚点与短摘录。
struct CandidatePageEvidence: Codable, Equatable, Identifiable {
    var id: String
    var url: String
    var finalURL: String?
    var title: String
    var siteName: String
    var publishedDateText: String?
    var fetchStatus: CandidateFetchStatus
    var bodyCoverage: Double
    var anchors: [String]
    var evidence: [TraceEvidence]
    var exclusionReason: String? = nil
}

/// 来源图边：方向为“当前页 → 上游/canonical 页”。
enum ProvenanceEdgeKind: String, Codable, Equatable {
    case redirect
    case canonical
    case explicitSource
    case sameText
}

struct ProvenanceEdge: Codable, Equatable {
    var fromPageID: String
    var toPageID: String
    var kind: ProvenanceEdgeKind
}

/// 判定结果（决策层不依赖 LLM）。
struct SourceTraceDecisionV2: Codable, Equatable {
    var resolution: SourceTraceResolution
    var selectedCandidateID: String?
    var confidence: Double
    var hasUnresolvedUpstream: Bool
    var reasonCodes: [String]
    var evidenceFamilies: [String]
    var bestSecondScoreGap: Double? = nil
}

enum SourceTraceValidationError: Error, Equatable {
    case verifiedRequiresFetchedBody
    case verifiedRequiresClosedSourceChain
    case verifiedRequiresBodyCoverage
    case verifiedRequiresAnchors
    case verifiedRequiresConfidence
    case verifiedRequiresEvidenceFamilies
    case verifiedRequiresUniqueRoot
    case verifiedRequiresScoreGap
    case verifiedCandidateExcluded
    case selectedCandidateMissing
    case excerptTooLong
    case nonHTTPURL(String)
    case oversizedArtifact
}

/// V2 溯源产物：一次可审计溯源的全部证据与决策。
struct SourceTraceArtifactV2: Codable, Equatable {
    var schemaVersion: Int = 2
    var stemHash: String
    var attemptID: String
    var queryRuns: [SearchRunEvidence]
    var candidates: [CandidatePageEvidence]
    var edges: [ProvenanceEdge]
    var decision: SourceTraceDecisionV2
    var createdAt: Date

    /// 持久化前硬门禁：verifiedSource 必须有已抓取正文且来源链闭合。
    func validatedForPersistence() throws {
        if let selectedID = decision.selectedCandidateID,
           !candidates.contains(where: { $0.id == selectedID }) {
            throw SourceTraceValidationError.selectedCandidateMissing
        }
        if decision.resolution == .verifiedSource {
            guard let selectedID = decision.selectedCandidateID,
                  let selected = candidates.first(where: { $0.id == selectedID }) else {
                throw SourceTraceValidationError.selectedCandidateMissing
            }
            if selected.fetchStatus != .succeeded {
                throw SourceTraceValidationError.verifiedRequiresFetchedBody
            }
            if selected.bodyCoverage < 0.60 {
                throw SourceTraceValidationError.verifiedRequiresBodyCoverage
            }
            if Set(selected.anchors.filter { !$0.isEmpty }).count < 2 {
                throw SourceTraceValidationError.verifiedRequiresAnchors
            }
            if decision.confidence < 0.85 {
                throw SourceTraceValidationError.verifiedRequiresConfidence
            }
            let nonBodyFamilies = Set(decision.evidenceFamilies.filter { $0 != TraceEvidenceKind.bodyMatch.rawValue })
            if nonBodyFamilies.count < 2 {
                throw SourceTraceValidationError.verifiedRequiresEvidenceFamilies
            }
            guard let gap = decision.bestSecondScoreGap, gap >= 0.15 else {
                throw SourceTraceValidationError.verifiedRequiresScoreGap
            }
            if let exclusion = selected.exclusionReason,
               !exclusion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw SourceTraceValidationError.verifiedCandidateExcluded
            }
            if decision.hasUnresolvedUpstream {
                throw SourceTraceValidationError.verifiedRequiresClosedSourceChain
            }
            if sourceRoots(reachableFrom: selectedID).count != 1 {
                throw SourceTraceValidationError.verifiedRequiresUniqueRoot
            }
        }

        for candidate in candidates {
            try validateHTTPURL(candidate.url)
            if let finalURL = candidate.finalURL {
                try validateHTTPURL(finalURL)
            }
            for evidence in candidate.evidence {
                if Array(evidence.excerpt).count > 160 {
                    throw SourceTraceValidationError.excerptTooLong
                }
            }
        }
        for edge in edges {
            let ids = Set(candidates.map(\.id))
            guard ids.contains(edge.fromPageID), ids.contains(edge.toPageID) else {
                throw SourceTraceValidationError.selectedCandidateMissing
            }
        }
        if let data = try? JSONEncoder().encode(self), data.count > 64 * 1024 {
            throw SourceTraceValidationError.oversizedArtifact
        }
    }

    /// 生产持久化只保留查询哈希，不保留可还原题干的查询原文。
    func redactedForPersistence() -> SourceTraceArtifactV2 {
        var copy = self
        copy.queryRuns = queryRuns.map { run in
            var redacted = run
            if !run.query.isEmpty {
                redacted.queryHash = SHA256.hash(data: Data(run.query.utf8))
                    .map { String(format: "%02x", $0) }
                    .joined()
            }
            redacted.query = ""
            return redacted
        }
        return copy
    }

    private func sourceRoots(reachableFrom selectedID: String) -> Set<String> {
        let outgoing = Dictionary(grouping: edges, by: \.fromPageID)
        var roots: Set<String> = []
        var visited: Set<String> = []
        var stack = [selectedID]
        while let current = stack.popLast() {
            guard visited.insert(current).inserted else { continue }
            let upstream = (outgoing[current] ?? []).map(\.toPageID)
            if upstream.isEmpty {
                roots.insert(current)
            } else {
                stack.append(contentsOf: upstream)
            }
        }
        return roots
    }

    private func validateHTTPURL(_ urlString: String) throws {
        guard let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            throw SourceTraceValidationError.nonHTTPURL(urlString)
        }
    }
}
