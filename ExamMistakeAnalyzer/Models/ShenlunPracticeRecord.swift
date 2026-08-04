import Foundation
import SwiftData

/// 申论答题工作台会话记录（扁平、CloudKit 安全；复杂结构以 JSON 字符串保存）。
@Model
final class ShenlunPracticeRecord {
    var id: UUID = UUID()
    var taskRequirement: String = ""
    private var annotationsJSON: String = "[]"
    private var candidatePointsJSON: String = "[]"
    private var draftsJSON: String = "[]"
    private var feedbackJSON: String = ""
    var answerDraft: String = ""
    var isSubmitted: Bool = false
    var submittedAt: Date?
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    init(
        id: UUID = UUID(),
        taskRequirement: String = "",
        annotations: [ShenlunMaterialAnnotation] = [],
        candidatePoints: [ShenlunCandidatePoint] = [],
        drafts: [ShenlunDraftVersion] = [],
        feedback: ShenlunFeedbackV2? = nil,
        answerDraft: String = "",
        isSubmitted: Bool = false,
        submittedAt: Date? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.taskRequirement = taskRequirement
        self.annotations = annotations
        self.candidatePoints = candidatePoints
        self.drafts = drafts
        self.feedback = feedback
        self.answerDraft = answerDraft
        self.isSubmitted = isSubmitted
        self.submittedAt = submittedAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var annotations: [ShenlunMaterialAnnotation] {
        get {
            guard let data = annotationsJSON.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode(
                    [ShenlunMaterialAnnotation].self,
                    from: data
                  ) else {
                return []
            }
            return decoded
        }
        set { annotationsJSON = encode(newValue) }
    }

    var candidatePoints: [ShenlunCandidatePoint] {
        get {
            guard let data = candidatePointsJSON.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode(
                    [ShenlunCandidatePoint].self,
                    from: data
                  ) else {
                return []
            }
            return decoded
        }
        set { candidatePointsJSON = encode(newValue) }
    }

    var drafts: [ShenlunDraftVersion] {
        get {
            guard let data = draftsJSON.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode(
                    [ShenlunDraftVersion].self,
                    from: data
                  ) else {
                return []
            }
            return decoded
        }
        set { draftsJSON = encode(newValue) }
    }

    var feedback: ShenlunFeedbackV2? {
        get {
            guard !feedbackJSON.isEmpty,
                  let data = feedbackJSON.data(using: .utf8) else { return nil }
            return try? JSONDecoder().decode(ShenlunFeedbackV2.self, from: data)
        }
        set {
            feedbackJSON = newValue.flatMap { try? JSONEncoder().encode($0) }
                .map { String(decoding: $0, as: UTF8.self) } ?? ""
        }
    }

    private func encode<T: Encodable>(_ value: T) -> String {
        (try? JSONEncoder().encode(value))
            .map { String(decoding: $0, as: UTF8.self) } ?? "[]"
    }
}
