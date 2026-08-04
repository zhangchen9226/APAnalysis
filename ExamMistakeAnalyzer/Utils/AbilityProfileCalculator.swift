import Foundation

/// 能力画像计算：口径分离，样本不足显示“数据不足”。
struct AbilityProfileCalculator {

    func compute(
        questions: [QuestionRecord],
        events: [StudyEventRecord],
        papers: [ExamPaperReview]
    ) -> AbilityProfile {
        var profile = AbilityProfile()

        profile.paperAccuracy = paperAccuracy(from: papers)
        profile.paperSpeed = paperSpeed(from: papers)
        profile.reviewRetention = reviewRetention(from: events)
        profile.mistakeMasteryRate = mistakeMasteryRate(from: questions)
        profile.repeatedErrorRate = repeatedErrorRate(from: questions)

        let weaknessAnalyzer = WeaknessAnalyzer()
        profile.supportedWeaknesses = weaknessAnalyzer.rank(records: questions, events: events)

        let typeCounts = Dictionary(grouping: questions, by: \.typeEnum)
        profile.moduleCounts = typeCounts
            .map { ModuleCount(type: $0.key, count: $0.value.count) }
            .sorted { $0.count > $1.count }

        var errorGroups: [ErrorCategory: Int] = [:]
        for record in questions {
            guard record.analysisV2 != nil
                    || !record.errorType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                continue
            }
            let category = stableErrorCategory(for: record)
            guard category != .other else { continue }
            errorGroups[category, default: 0] += 1
        }
        profile.errorRecurrence = errorGroups
            .map { ErrorRecurrenceCount(code: $0.key, count: $0.value) }
            .sorted { $0.count > $1.count }

        profile.historicalCounts = HistoricalMasteryCounts(
            total: questions.count,
            mastered: questions.filter { $0.masteryEnum == .mastered }.count,
            needsWork: questions.filter { $0.masteryEnum == .needsWork }.count
        )
        return profile
    }

    // MARK: - 各口径

    private func paperAccuracy(from papers: [ExamPaperReview]) -> AbilityMetric? {
        let valid = papers.filter { ExamPaperReviewAnalyzer.validate($0).isEmpty }
        let total = valid.map { ExamPaperReviewAnalyzer.analyze($0).totalQuestions }.reduce(0, +)
        let correct = valid.map { ExamPaperReviewAnalyzer.analyze($0).totalCorrect }.reduce(0, +)
        guard total > 0 else {
            return insufficientMetric(
                id: "paperAccuracy",
                title: "套卷正确率",
                source: "套卷复盘",
                reason: "请先保存一份完整且通过校验的套卷复盘"
            )
        }
        return AbilityMetric(
            id: "paperAccuracy",
            title: "套卷正确率",
            value: Double(correct) / Double(total),
            sampleSize: total,
            dateRange: dateRange(valid.map(\.dateTaken)),
            sourceDescription: "套卷复盘",
            insufficientDataReason: nil
        )
    }

    private func paperSpeed(from papers: [ExamPaperReview]) -> AbilityMetric? {
        let valid = papers.filter { ExamPaperReviewAnalyzer.validate($0).isEmpty }
        let total = valid.map { ExamPaperReviewAnalyzer.analyze($0).totalQuestions }.reduce(0, +)
        guard total > 0 else {
            return insufficientMetric(
                id: "paperSpeed",
                title: "秒/题",
                source: "套卷复盘",
                reason: "缺少完整套卷的模块题数与用时"
            )
        }
        let totalSeconds = valid.map { Double($0.totalTimeMinutes * 60) }.reduce(0, +)
        return AbilityMetric(
            id: "paperSpeed",
            title: "秒/题",
            value: totalSeconds / Double(total),
            sampleSize: total,
            dateRange: dateRange(valid.map(\.dateTaken)),
            sourceDescription: "套卷复盘",
            insufficientDataReason: nil
        )
    }

    private func reviewRetention(from events: [StudyEventRecord]) -> AbilityMetric? {
        let reviewEvents = events.filter {
            $0.kind == .review || $0.kind == .practice
        }
        let attempted = reviewEvents.map(\.attemptedCount).reduce(0, +)
        guard attempted > 0 else {
            return insufficientMetric(
                id: "reviewRetention",
                title: "复盘留存率",
                source: "复盘/训练事件",
                reason: "尚无已完成的复盘或训练事件"
            )
        }
        let correct = reviewEvents.map(\.correctCount).reduce(0, +)
        return AbilityMetric(
            id: "reviewRetention",
            title: "复盘留存率",
            value: Double(correct) / Double(attempted),
            sampleSize: attempted,
            dateRange: dateRange(reviewEvents.map(\.occurredAt)),
            sourceDescription: "复盘/训练事件",
            insufficientDataReason: nil
        )
    }

    private func mistakeMasteryRate(from questions: [QuestionRecord]) -> AbilityMetric? {
        guard !questions.isEmpty else {
            return insufficientMetric(
                id: "mistakeMasteryRate",
                title: "错题掌握率",
                source: "错题记录",
                reason: "尚未录入错题"
            )
        }
        let mastered = questions.filter { $0.masteryEnum == .mastered }.count
        return AbilityMetric(
            id: "mistakeMasteryRate",
            title: "错题掌握率",
            value: Double(mastered) / Double(questions.count),
            sampleSize: questions.count,
            dateRange: dateRange(questions.map(\.createdAt)),
            sourceDescription: "错题记录",
            insufficientDataReason: nil
        )
    }

    private func repeatedErrorRate(from questions: [QuestionRecord]) -> AbilityMetric? {
        var groups: [ErrorCategory: Int] = [:]
        for record in questions {
            guard record.analysisV2 != nil
                    || !record.errorType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                continue
            }
            let category = stableErrorCategory(for: record)
            guard category != .other else { continue }
            groups[category, default: 0] += 1
        }
        let repeated = groups.values.filter { $0 >= 2 }.count
        guard !groups.isEmpty else {
            return insufficientMetric(
                id: "repeatedErrorRate",
                title: "重复错因占比",
                source: "稳定错因统计",
                reason: "尚无结构化错因样本"
            )
        }
        return AbilityMetric(
            id: "repeatedErrorRate",
            title: "重复错因占比",
            value: Double(repeated) / Double(groups.count),
            sampleSize: questions.count,
            dateRange: dateRange(questions.map(\.createdAt)),
            sourceDescription: "稳定错因统计",
            insufficientDataReason: nil
        )
    }

    private func stableErrorCategory(for record: QuestionRecord) -> ErrorCategory {
        if let v2 = record.analysisV2 {
            return v2.diagnosis.errorCode
        }
        return ErrorCategory.normalize(record.errorType)
    }

    private func dateRange(_ dates: [Date]) -> ClosedRange<Date>? {
        guard let first = dates.min(), let last = dates.max() else { return nil }
        return first...last
    }

    private func insufficientMetric(
        id: String,
        title: String,
        source: String,
        reason: String
    ) -> AbilityMetric {
        AbilityMetric(
            id: id,
            title: title,
            value: nil,
            sampleSize: 0,
            dateRange: nil,
            sourceDescription: source,
            insufficientDataReason: reason
        )
    }
}
