import Foundation

/// 分析输入（校验器与提示词构建共用；不含图片）。
struct AnalysisInput: Equatable {
    var questionType: QuestionType
    var stem: String
    var options: [String]
    var correctAnswer: String
    var userAnswer: String
    var userReason: String
    var difficulty: Int

    init(
        questionType: QuestionType = .qita,
        stem: String = "",
        options: [String] = [],
        correctAnswer: String = "",
        userAnswer: String = "",
        userReason: String = "",
        difficulty: Int = 3
    ) {
        self.questionType = questionType
        self.stem = stem
        self.options = options
        self.correctAnswer = correctAnswer
        self.userAnswer = userAnswer
        self.userReason = userReason
        self.difficulty = difficulty
    }
}

/// 缺失的输入字段。任何分析都不得根据缺失字段编造用户思维过程。
enum AnalysisInputField: String, Codable, CaseIterable {
    case userAnswer
    case userReason
}

/// 稳定思维错误代码：用于统计聚合与专项训练定位，不随提示词措辞变化。
enum ThinkingErrorCode: String, Codable, CaseIterable {
    case evidenceSkipped
    case ruleMisapplied
    case prematureConclusion
    case overAssociation
    case calculationPathInefficient
    case timeAllocationError
    case unknown
}

/// 诊断：错因、证据与信息缺口。
struct AnalysisDiagnosis: Codable, Equatable {
    var errorCode: ErrorCategory
    var thinkingCode: ThinkingErrorCode
    var headline: String
    var evidence: [String]
    var confidence: Double
    var missingInputs: [AnalysisInputField]
}

/// 用户选择与正确选项的对照。
struct AnswerContrast: Codable, Equatable {
    var userChoice: String
    var correctChoice: String
    var decisiveDifference: String
}

/// 解法：核心思路与步骤。
struct AnalysisSolution: Codable, Equatable {
    var key: String
    var steps: [String]
}

/// 可执行行动：动作 + 触发条件 + 自检标准。
struct AnalysisAction: Codable, Equatable {
    var action: String
    var trigger: String
    var check: String
}

/// 选项点评。
struct OptionNote: Codable, Equatable {
    enum Verdict: String, Codable {
        case correct
        case wrong
    }

    var option: String
    var verdict: Verdict
    var reason: String
}

/// 错题分析 V2 合同。核心信息在首屏可见，细节可折叠。
struct AIAnalysisV2: Codable, Equatable {
    var schemaVersion: Int = 2
    var diagnosis: AnalysisDiagnosis
    var contrast: AnswerContrast
    var solution: AnalysisSolution
    var actions: [AnalysisAction]
    var knowledgeTags: [String]
    var trap: String
    var optionNotes: [OptionNote]

    /// 全部文本字段的分句集合（用于重复检测与测试断言）。
    var allSentences: [String] {
        var sentences: [String] = []
        sentences.append(contentsOf: AnalysisNormalizer.splitSentences(diagnosis.headline))
        for item in diagnosis.evidence {
            sentences.append(contentsOf: AnalysisNormalizer.splitSentences(item))
        }
        sentences.append(contentsOf: AnalysisNormalizer.splitSentences(contrast.decisiveDifference))
        sentences.append(contentsOf: AnalysisNormalizer.splitSentences(solution.key))
        for step in solution.steps {
            sentences.append(contentsOf: AnalysisNormalizer.splitSentences(step))
        }
        for action in actions {
            sentences.append(contentsOf: AnalysisNormalizer.splitSentences(action.action))
            sentences.append(contentsOf: AnalysisNormalizer.splitSentences(action.trigger))
            sentences.append(contentsOf: AnalysisNormalizer.splitSentences(action.check))
        }
        sentences.append(contentsOf: AnalysisNormalizer.splitSentences(trap))
        for note in optionNotes {
            sentences.append(contentsOf: AnalysisNormalizer.splitSentences(note.reason))
        }
        return sentences
    }
}
