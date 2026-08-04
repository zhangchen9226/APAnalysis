import Foundation
import SwiftData

/// 单篇文章的分析状态记录（扁平、CloudKit 安全：无 unique、无关系）。
@Model
final class ShenlunArticleAnalysisRecord {
    var id: UUID = UUID()
    var articleURL: String = ""
    var bodyFingerprint: String = ""
    var stateRaw: String = "pending"
    var schemaVersion: Int = 2
    var pipelineVersion: String = "v2.0.0"
    var analyzedAt: Date?
    var errorCode: String = ""
    var acceptedCount: Int = 0
    var rejectedCount: Int = 0

    init(
        id: UUID = UUID(),
        articleURL: String = "",
        bodyFingerprint: String = "",
        stateRaw: String = "pending",
        pipelineVersion: String = "v2.0.0",
        analyzedAt: Date? = nil,
        acceptedCount: Int = 0,
        rejectedCount: Int = 0
    ) {
        self.id = id
        self.articleURL = articleURL
        self.bodyFingerprint = bodyFingerprint
        self.stateRaw = stateRaw
        self.pipelineVersion = pipelineVersion
        self.analyzedAt = analyzedAt
        self.acceptedCount = acceptedCount
        self.rejectedCount = rejectedCount
    }
}

/// 文章分析状态。
enum ShenlunArticleState: String, CaseIterable, Equatable {
    case pending
    case running
    case succeeded
    case partial
    case failed
    case legacyNeedsReanalysis
}
