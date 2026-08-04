import Foundation

enum StudyTaskKind: String, Equatable, CaseIterable {
    case dueReview
    case weaknessDrill
    case politicalTopic
    case shenlunReading
    case shenlunWorkbench
}

/// 计划任务：稳定键 = 日期 + 类型 + 来源 ID；标题/理由/来源/预算/完成规则齐备。
struct StudyTask: Equatable, Identifiable {
    var id: String
    var kind: StudyTaskKind
    var title: String
    var reason: String
    var sourceSection: String
    var estimatedMinutes: Int
    var completionRule: String
    var requiredEventCount: Int = 1
}

/// 按日稳定的学习计划。
struct DailyStudyPlan: Equatable {
    var dateKey: String
    var tasks: [StudyTask]

    var totalMinutes: Int {
        tasks.map(\.estimatedMinutes).reduce(0, +)
    }
}

// MARK: - 构建器输入（具名场景，测试可注入）

enum DueReviewInput: Equatable {
    case none
    case ten
    case many
    case count(Int)
}

enum WeaknessInput: Equatable {
    case insufficientData
    case supported(QuestionType)
}

enum PoliticalInput: Equatable {
    case unavailable
    case available
}

enum ShenlunInput: Equatable {
    case unavailable
    case available
}
