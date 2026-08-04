import Foundation

/// 离线方法卡：来源与审核人齐备，版本化。
struct StudyCard: Codable, Equatable, Identifiable {
    var id: String
    var module: QuestionType
    var subtype: String
    var front: String
    var back: String
    var workedExample: String
    var trap: String
    var source: String
    var reviewer: String
    var version: String
    var reviewedDate: String
}

enum StudyCardValidationError: Equatable {
    case duplicateIDs
    case emptyContent(String)
    case unknownModule(String)
    case unsupportedVersion(String)
}

/// 卡组学习事件（用于今日计划与能力画像）。
enum StudyCardReviewConfidence: Int, Equatable, CaseIterable {
    case forget = 1
    case unsure = 2
    case recall = 3
    case solid = 4
    case mastered = 5

    var intervalDays: Int {
        switch self {
        case .forget, .unsure: 1
        case .recall, .solid: 3
        case .mastered: 7
        }
    }
}
