import Foundation

/// DeepSeek 返回的结构化分析结果。字段与提示词中要求的 JSON 一一对应。
struct AIAnalysisResult: Codable, Equatable {
    var errorType: String          // 错误类型 / 错因分类
    var thinkingBug: String        // 思维漏洞
    var knowledgePoint: String     // 涉及知识点
    var whyCorrectAnswerIsRight: String
    var whyUserAnswerIsWrong: String
    var improvementSuggestion: String
    var similarTrap: String        // 类似陷阱提醒
    var nextPracticeAdvice: String // 后续训练建议
    var solutionWalkthrough: String // 正确解题步骤
    var optionAnalysis: String     // 逐选项分析
    var examTip: String            // 应试技巧

    enum CodingKeys: String, CodingKey {
        case errorType
        case thinkingBug
        case knowledgePoint
        case whyCorrectAnswerIsRight
        case whyUserAnswerIsWrong
        case improvementSuggestion
        case similarTrap
        case nextPracticeAdvice
        case solutionWalkthrough
        case optionAnalysis
        case examTip
    }

    /// 容错解码：缺失字段填空字符串，避免一个字段缺失导致整体解析失败。
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func str(_ key: CodingKeys) -> String {
            (try? c.decode(String.self, forKey: key)) ?? ""
        }
        errorType = str(.errorType)
        thinkingBug = str(.thinkingBug)
        knowledgePoint = str(.knowledgePoint)
        whyCorrectAnswerIsRight = str(.whyCorrectAnswerIsRight)
        whyUserAnswerIsWrong = str(.whyUserAnswerIsWrong)
        improvementSuggestion = str(.improvementSuggestion)
        similarTrap = str(.similarTrap)
        nextPracticeAdvice = str(.nextPracticeAdvice)
        solutionWalkthrough = str(.solutionWalkthrough)
        optionAnalysis = str(.optionAnalysis)
        examTip = str(.examTip)
    }

    init(errorType: String = "", thinkingBug: String = "", knowledgePoint: String = "",
         whyCorrectAnswerIsRight: String = "", whyUserAnswerIsWrong: String = "",
         improvementSuggestion: String = "", similarTrap: String = "", nextPracticeAdvice: String = "",
         solutionWalkthrough: String = "", optionAnalysis: String = "", examTip: String = "") {
        self.errorType = errorType
        self.thinkingBug = thinkingBug
        self.knowledgePoint = knowledgePoint
        self.whyCorrectAnswerIsRight = whyCorrectAnswerIsRight
        self.whyUserAnswerIsWrong = whyUserAnswerIsWrong
        self.improvementSuggestion = improvementSuggestion
        self.similarTrap = similarTrap
        self.nextPracticeAdvice = nextPracticeAdvice
        self.solutionWalkthrough = solutionWalkthrough
        self.optionAnalysis = optionAnalysis
        self.examTip = examTip
    }
}
