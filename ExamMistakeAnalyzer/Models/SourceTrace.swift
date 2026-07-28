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
