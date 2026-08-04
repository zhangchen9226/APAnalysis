import Foundation
import SwiftData

/// 单模块作答统计。
struct ExamPaperModuleEntry: Codable, Equatable {
    var module: QuestionType
    var questionCount: Int
    var correctCount: Int
    var timeMinutes: Int
}

/// 结构化套卷复盘（模块统计 + 四类错因 + 下套目标）。
@Model
final class ExamPaperReview {
    var id: UUID = UUID()
    var paperName: String = ""
    var examType: String = ""
    var dateTaken: Date = Date()
    var totalScore: Int = 0
    var totalTimeMinutes: Int = 0
    private var moduleEntriesJSON: String = "[]"
    var knowledgeGapCount: Int = 0
    var methodUnfamiliarCount: Int = 0
    var carelessCount: Int = 0
    var timeShortageCount: Int = 0
    var notes: String = ""
    var nextAccuracyTarget: Double = 0
    var nextTimeTargetSecondsPerQuestion: Double = 0
    private var linkedQuestionIDsJSON: String = "[]"
    var createdAt: Date = Date()

    init(
        id: UUID = UUID(),
        paperName: String = "",
        examType: String = "",
        dateTaken: Date = Date(),
        totalScore: Int = 0,
        totalTimeMinutes: Int = 0,
        moduleEntries: [ExamPaperModuleEntry] = [],
        knowledgeGapCount: Int = 0,
        methodUnfamiliarCount: Int = 0,
        carelessCount: Int = 0,
        timeShortageCount: Int = 0,
        notes: String = "",
        nextAccuracyTarget: Double = 0,
        nextTimeTargetSecondsPerQuestion: Double = 0,
        linkedQuestionIDs: [UUID] = [],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.paperName = paperName
        self.examType = examType
        self.dateTaken = dateTaken
        self.totalScore = totalScore
        self.totalTimeMinutes = totalTimeMinutes
        self.moduleEntries = moduleEntries
        self.knowledgeGapCount = knowledgeGapCount
        self.methodUnfamiliarCount = methodUnfamiliarCount
        self.carelessCount = carelessCount
        self.timeShortageCount = timeShortageCount
        self.notes = notes
        self.nextAccuracyTarget = nextAccuracyTarget
        self.nextTimeTargetSecondsPerQuestion = nextTimeTargetSecondsPerQuestion
        self.linkedQuestionIDs = linkedQuestionIDs
        self.createdAt = createdAt
    }

    var moduleEntries: [ExamPaperModuleEntry] {
        get {
            guard let data = moduleEntriesJSON.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode(
                    [ExamPaperModuleEntry].self,
                    from: data
                  ) else {
                return []
            }
            return decoded
        }
        set {
            moduleEntriesJSON = (try? JSONEncoder().encode(newValue))
                .map { String(decoding: $0, as: UTF8.self) } ?? "[]"
        }
    }

    var linkedQuestionIDs: [UUID] {
        get {
            guard let data = linkedQuestionIDsJSON.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode([UUID].self, from: data) else {
                return []
            }
            return decoded
        }
        set {
            linkedQuestionIDsJSON = (try? JSONEncoder().encode(newValue))
                .map { String(decoding: $0, as: UTF8.self) } ?? "[]"
        }
    }
}
