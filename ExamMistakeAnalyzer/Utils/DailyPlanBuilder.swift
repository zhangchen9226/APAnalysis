import Foundation

/// 可解释的今日计划：优先级 到期复习 → 有证据弱项 → 政治理论 → 申论；
/// 超出时间预算的低优先级任务被截断；无证据绝不虚构弱项任务。
struct DailyPlanBuilder {
    var calendar: Calendar

    static var fixture: DailyPlanBuilder {
        DailyPlanBuilder(calendar: .beijingFixture)
    }

    func build(
        date: Date,
        availableMinutes: Int,
        dueReviews: DueReviewInput,
        weakness: WeaknessInput,
        political: PoliticalInput,
        shenlun: ShenlunInput
    ) -> DailyStudyPlan {
        let key = Self.dateKey(for: date, calendar: calendar)
        var tasks: [StudyTask] = []

        let reviewCount: Int
        switch dueReviews {
        case .none: reviewCount = 0
        case .ten: reviewCount = 10
        case .many: reviewCount = 20
        case .count(let count): reviewCount = max(0, count)
        }
        if reviewCount > 0 {
            tasks.append(StudyTask(
                id: "\(key)-due-review",
                kind: .dueReview,
                title: "完成 \(reviewCount) 道到期复习",
                reason: "\(reviewCount) 道已到复习时间",
                sourceSection: "训练 · 复盘",
                estimatedMinutes: min(reviewCount * 2, 20),
                completionRule: "提交全部到期题的自评",
                requiredEventCount: reviewCount
            ))
        }

        if case .supported(let type) = weakness {
            tasks.append(StudyTask(
                id: "\(key)-weakness",
                kind: .weaknessDrill,
                title: "\(type.rawValue) 专项训练",
                reason: "该模块近期错误率高于其他模块（依据稳定错因统计）",
                sourceSection: "训练 · 专项",
                estimatedMinutes: 15,
                completionRule: "完成一次专项训练并提交结果"
            ))
        }

        if political == .available {
            tasks.append(StudyTask(
                id: "\(key)-political",
                kind: .politicalTopic,
                title: "政治理论：学一个专题并测验",
                reason: "仍有未完成的政治理论专题",
                sourceSection: "训练 · 政治理论",
                estimatedMinutes: 10,
                completionRule: "专题测验通过"
            ))
        }

        if shenlun == .available {
            tasks.append(StudyTask(
                id: "\(key)-shenlun-read",
                kind: .shenlunReading,
                title: "申论：阅读一篇素材",
                reason: "素材库有未读的已审核文章",
                sourceSection: "素材 · 申论",
                estimatedMinutes: 15,
                completionRule: "阅读并记录批注"
            ))
        }

        var total = 0
        let kept = tasks.filter { task in
            guard total + task.estimatedMinutes <= availableMinutes else { return false }
            total += task.estimatedMinutes
            return true
        }
        return DailyStudyPlan(dateKey: key, tasks: kept)
    }

    static func dateKey(for date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
