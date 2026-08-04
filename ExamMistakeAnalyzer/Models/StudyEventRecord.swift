import Foundation
import SwiftData

enum StudyEventKind: String, Codable, CaseIterable {
    case review
    case practice
    case political
    case shenlun
    case paperReview
    case reading
}

/// 统一学习事件（只存 ID 与元数据，不存题目正文）。
@Model
final class StudyEventRecord {
    var id: UUID = UUID()
    var kindRaw: String = StudyEventKind.review.rawValue
    var occurredAt: Date = Date()
    var module: String = ""
    var sourceID: String = ""
    var planTaskKey: String?
    var attemptedCount: Int = 0
    var correctCount: Int = 0
    var durationSeconds: Int = 0
    var outcomeRaw: String = ""
    private var metadataJSON: String = "{}"

    init(
        id: UUID = UUID(),
        kind: StudyEventKind = .review,
        occurredAt: Date = Date(),
        module: String = "",
        sourceID: String = "",
        planTaskKey: String? = nil,
        attemptedCount: Int = 0,
        correctCount: Int = 0,
        durationSeconds: Int = 0,
        outcome: String = "",
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.kindRaw = kind.rawValue
        self.occurredAt = occurredAt
        self.module = module
        self.sourceID = sourceID
        self.planTaskKey = planTaskKey
        self.attemptedCount = attemptedCount
        self.correctCount = correctCount
        self.durationSeconds = durationSeconds
        self.outcomeRaw = outcome
        self.metadata = metadata
    }

    var kind: StudyEventKind {
        get { StudyEventKind(rawValue: kindRaw) ?? .review }
        set { kindRaw = newValue.rawValue }
    }

    var metadata: [String: String] {
        get {
            guard let data = metadataJSON.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode([String: String].self, from: data) else {
                return [:]
            }
            return decoded
        }
        set {
            metadataJSON = (try? JSONEncoder().encode(newValue))
                .map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        }
    }
}
