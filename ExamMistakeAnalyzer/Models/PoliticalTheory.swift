import Foundation

/// 版本化、带来源的政治理论内容包。
struct PoliticalTheoryCatalog: Codable, Equatable {
    var schemaVersion: Int
    var reviewedDate: String
    var items: [PoliticalTheoryItem]
    var questions: [PoliticalTheoryQuestion]
}

struct PoliticalTheoryItem: Codable, Equatable, Identifiable {
    var id: String
    var category: String
    var title: String
    var shortExplanation: String
    var keyPoints: [String]
    var publisher: String
    var sourceURL: URL
    var publishedDate: String
    var effectiveDate: String?
    var checkedDate: String
    var catalogVersion: String
}

struct PoliticalTheoryQuestion: Codable, Equatable, Identifiable {
    var id: String
    var itemIDs: [String]
    var stem: String
    var options: [String]
    var correctIndex: Int
    var explanation: String
    var sourceIDs: [String]
}

enum PoliticalTheoryValidationError: Equatable {
    case duplicateIDs
    case missingSource
    case unsupportedSchema(Int)
    case invalidAnswer(String)
    case staleItem(String)
}
