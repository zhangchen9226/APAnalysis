import Foundation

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
}

enum SourceTraceValidationError: Error, Equatable {
    case verifiedRequiresFetchedBody
    case verifiedRequiresClosedSourceChain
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
        if decision.resolution == .verifiedSource {
            guard let selectedID = decision.selectedCandidateID,
                  let selected = candidates.first(where: { $0.id == selectedID }) else {
                throw SourceTraceValidationError.selectedCandidateMissing
            }
            if selected.fetchStatus != .succeeded {
                throw SourceTraceValidationError.verifiedRequiresFetchedBody
            }
            if decision.hasUnresolvedUpstream {
                throw SourceTraceValidationError.verifiedRequiresClosedSourceChain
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

    private func validateHTTPURL(_ urlString: String) throws {
        guard let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            throw SourceTraceValidationError.nonHTTPURL(urlString)
        }
    }
}
