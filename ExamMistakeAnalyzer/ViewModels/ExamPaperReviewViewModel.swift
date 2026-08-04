import Foundation
import SwiftData

/// 套卷复盘编辑器：内联校验 + 实时汇总；保存产生 paperReview 学习事件。
@MainActor
final class ExamPaperReviewViewModel: ObservableObject {
    @Published var paperName = ""
    @Published var examType = "行测"
    @Published var dateTaken = Date()
    @Published var totalTimeMinutes = 0
    @Published var totalScore = 0
    @Published var moduleEntries: [ExamPaperModuleEntry] = ExamPaperReviewViewModel.defaultEntries
    @Published var knowledgeGapCount = 0
    @Published var methodUnfamiliarCount = 0
    @Published var carelessCount = 0
    @Published var timeShortageCount = 0
    @Published var notes = ""
    @Published var nextAccuracyTarget = 0.80
    @Published var nextTimeTargetSecondsPerQuestion = 60.0
    @Published var validationErrors: [ExamPaperValidationError] = []
    @Published var savedMessage: String?
    @Published var saveError: String?

    static var defaultEntries: [ExamPaperModuleEntry] {
        [
            .init(module: .yuyan, questionCount: 40, correctCount: 0, timeMinutes: 0),
            .init(module: .panduan, questionCount: 40, correctCount: 0, timeMinutes: 0),
            .init(module: .shuliang, questionCount: 15, correctCount: 0, timeMinutes: 0),
            .init(module: .ziliao, questionCount: 20, correctCount: 0, timeMinutes: 0),
            .init(module: .changshi, questionCount: 20, correctCount: 0, timeMinutes: 0),
            .init(module: .zhengzhiLilun, questionCount: 20, correctCount: 0, timeMinutes: 0),
        ]
    }

    var analysis: ExamPaperReviewAnalysis {
        ExamPaperReviewAnalyzer.analyze(draft)
    }

    var draft: ExamPaperReview {
        ExamPaperReview(
            paperName: paperName,
            examType: examType,
            dateTaken: dateTaken,
            totalScore: totalScore,
            totalTimeMinutes: totalTimeMinutes,
            moduleEntries: moduleEntries,
            knowledgeGapCount: knowledgeGapCount,
            methodUnfamiliarCount: methodUnfamiliarCount,
            carelessCount: carelessCount,
            timeShortageCount: timeShortageCount,
            notes: notes,
            nextAccuracyTarget: nextAccuracyTarget,
            nextTimeTargetSecondsPerQuestion: nextTimeTargetSecondsPerQuestion
        )
    }

    @discardableResult
    func validate() -> [ExamPaperValidationError] {
        let errors = ExamPaperReviewAnalyzer.validate(draft)
        validationErrors = errors
        return errors
    }

    func save(into context: ModelContext, eventStore: StudyEventStore) throws {
        guard validate().isEmpty else { return }
        let review = draft
        context.insert(review)
        eventStore.insert(StudyEventRecord(
            kind: .paperReview,
            occurredAt: .now,
            module: examType,
            sourceID: review.id.uuidString,
            attemptedCount: analysis.totalQuestions,
            correctCount: analysis.totalCorrect,
            durationSeconds: analysis.secondsPerQuestion > 0
                ? Int(analysis.secondsPerQuestion * Double(analysis.totalQuestions))
                : 0,
            outcome: "saved"
        ))
        do {
            try context.save()
            saveError = nil
            savedMessage = "已保存《\(paperName)》套卷复盘"
        } catch {
            context.rollback()
            saveError = error.localizedDescription
            throw error
        }
    }
}
