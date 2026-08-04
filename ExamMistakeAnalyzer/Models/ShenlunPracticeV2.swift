import Foundation

/// AI 辅助反馈：绝不宣称官方评分。
struct ShenlunFeedbackV2: Codable, Equatable {
    var schemaVersion: Int = 2
    var displayTitle: String
    var summary: String
    var strengths: [String]
    var weaknesses: [String]
    var suggestions: [String]
    var disclaimer: String = "AI 辅助分析，不代表官方阅卷分数"
}

/// 素材批注。
struct ShenlunMaterialAnnotation: Codable, Equatable {
    var materialGroupKey: String
    var note: String
}

/// 从素材中提取的候选要点。
struct ShenlunCandidatePoint: Codable, Equatable {
    var text: String
    var evidenceExcerpt: String
}

/// 一版作答草稿。
struct ShenlunDraftVersion: Codable, Equatable, Identifiable {
    var id: UUID
    var createdAt: Date
    var content: String
}
