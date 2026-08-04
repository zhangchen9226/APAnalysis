import Foundation
import SwiftData

/// 套卷复盘编辑器：内联校验 + 实时汇总；保存产生 paperReview 学习事件。
@MainActor
final class ExamPaperReviewViewModel: ObservableObject {
    @Published var paperName = ""
    @Published var examType = "行测"
    @Published var dateTaken = Date()
    @Published var totalTimeMinutes = 0
    @Published var moduleEntries: [ExamPaperModuleEntry] = ExamPaperReviewViewModel.defaultEntries
    @Published var knowledgeGapCount = 0
    @Published var methodUnfamiliarCount = 0
    @Published var carelessCount = 0
    @Published var timeShortageCount = 0
    @Published var notes = ""
    @Published var validationErrors: [ExamPaperValidationError] = []
    @Published var savedMessage: String?

    static var defaultEntries: [ExamPaperModuleEntry] {
        [
            .init(module: .yuyan, questionCount: 40, correctCount: 30, timeMinutes: 40),
            .init(module: .panduan, questionCount: 40, correctCount: 32, timeMinutes: 35),
            .init(module: .shuliang, questionCount: 15, correctCount: 8, timeMinutes: 20),
            .init(module: .ziliao, questionCount: 20, correctCount: 12, timeMinutes: 25),
            .init(module: .changshi, questionCount: 20, correctCount: 12, timeMinutes: 15),
            .init(module: .zhengzhiLilun, questionCount: 20, correctCount: 12, timeMinutes: 15),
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
            totalTimeMinutes: totalTimeMinutes,
            moduleEntries: moduleEntries,
            knowledgeGapCount: knowledgeGapCount,
            methodUnfamiliarCount: methodUnfamiliarCount,
            carelessCount: carelessCount,
            timeShortageCount: timeShortageCount,
            notes: notes,
            nextAccuracyTarget: 0,
            nextTimeTargetSecondsPerQuestion: 0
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
        try context.save()
        savedMessage = "已保存《\(paperName)》套卷复盘"
    }
}
