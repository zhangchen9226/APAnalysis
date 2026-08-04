import Foundation

enum ExamPaperValidationError: Equatable {
    case correctExceedsQuestions(String)
    case negativeTime
    case moduleTotalsMismatch
    case causeCountExceedsIncorrect
    case emptyPaperCannotBeComplete
}

struct ExamPaperReviewAnalysis: Equatable {
    var totalQuestions: Int
    var totalCorrect: Int
    var accuracy: Double
    var secondsPerQuestion: Double
    var causeCountSum: Int
}

/// 套卷复盘纯函数：汇总、精确口径与不变量校验。
struct ExamPaperReviewAnalyzer {

    static func analyze(_ review: ExamPaperReview) -> ExamPaperReviewAnalysis {
        let totalQuestions = review.moduleEntries.map(\.questionCount).reduce(0, +)
        let totalCorrect = review.moduleEntries.map(\.correctCount).reduce(0, +)
        let totalMinutes = review.moduleEntries.map(\.timeMinutes).reduce(0, +)
        let accuracy = totalQuestions == 0 ? 0 : Double(totalCorrect) / Double(totalQuestions)
        let secondsPerQuestion = totalQuestions == 0
            ? 0
            : Double(totalMinutes * 60) / Double(totalQuestions)
        let causeCountSum = review.carelessCount
            + review.knowledgeGapCount
            + review.methodUnfamiliarCount
            + review.timeShortageCount
        return ExamPaperReviewAnalysis(
            totalQuestions: totalQuestions,
            totalCorrect: totalCorrect,
            accuracy: accuracy,
            secondsPerQuestion: secondsPerQuestion,
            causeCountSum: causeCountSum
        )
    }

    static func validate(_ review: ExamPaperReview) -> [ExamPaperValidationError] {
        var errors: [ExamPaperValidationError] = []
        for entry in review.moduleEntries {
            if entry.correctCount > entry.questionCount {
                errors.append(.correctExceedsQuestions(entry.module.rawValue))
            }
            if entry.timeMinutes < 0 || entry.questionCount < 0 || entry.correctCount < 0 {
                errors.append(.negativeTime)
            }
        }
        let analysis = analyze(review)
        let moduleMinutes = review.moduleEntries.map(\.timeMinutes).reduce(0, +)
        if !review.moduleEntries.isEmpty, moduleMinutes != review.totalTimeMinutes {
            errors.append(.moduleTotalsMismatch)
        }
        if analysis.causeCountSum > (analysis.totalQuestions - analysis.totalCorrect) {
            errors.append(.causeCountExceedsIncorrect)
        }
        if analysis.totalQuestions == 0 {
            errors.append(.emptyPaperCannotBeComplete)
        }
        return errors
    }
}
