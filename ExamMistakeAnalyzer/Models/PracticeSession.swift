import Foundation

/// 一次专项训练的完成结果（用于学习事件与能力画像）。
struct PracticeSessionResult: Equatable {
    var attemptedCount: Int
    var correctCount: Int
    var durationSeconds: Int
    var targetErrorCodes: [String]
    var sourceType: String
}

/// 专项训练会话。
struct PracticeSession: Equatable {
    var id: UUID
    var questions: [PracticeQuestionV2]
    var startedAt: Date
    var result: PracticeSessionResult?
}
