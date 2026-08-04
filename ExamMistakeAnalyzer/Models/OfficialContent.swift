import Foundation

enum OfficialContentKind: String, Codable, CaseIterable {
    case currentAffairs
    case examCalendar
    case positionRule
}

/// 外部权威内容的最小溯源合同：来源、日期、版本、失效策略齐备。
struct OfficialContentRecord: Codable, Equatable, Identifiable {
    var id: String
    var kind: OfficialContentKind
    var officialPublisher: String
    var canonicalSourceURL: URL
    var publishedDate: String
    var effectiveDate: String?
    var checkedDate: String
    var jurisdiction: String
    var exam: String?
    var schemaVersion: Int
    var version: String
    var normalizedFacts: [String]
    var expirationPolicy: String
}

struct OfficialContentPayload: Codable, Equatable {
    var schemaVersion: Int
    var records: [OfficialContentRecord]
}

/// 缓存快照：保留最近一次成功数据与检查时间。
struct OfficialContentSnapshot: Codable, Equatable {
    var payload: OfficialContentPayload?
    var checkedAt: Date
    var lastError: String?
}
