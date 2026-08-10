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

    /// 长度裁剪 + 跨字段近重复收敛，保证详情页可扫读。
    func compacted() -> AIAnalysisResult {
        var result = self
        result.errorType = Self.clip(errorType, maxChars: 20)
        result.thinkingBug = Self.clip(thinkingBug, maxChars: 48)
        result.knowledgePoint = Self.clip(knowledgePoint, maxChars: 36)
        result.whyUserAnswerIsWrong = Self.clip(whyUserAnswerIsWrong, maxChars: 100)
        result.whyCorrectAnswerIsRight = Self.clip(whyCorrectAnswerIsRight, maxChars: 90)
        result.solutionWalkthrough = Self.clip(solutionWalkthrough, maxChars: 280)
        result.optionAnalysis = Self.clip(optionAnalysis, maxChars: 220)
        result.improvementSuggestion = Self.clip(improvementSuggestion, maxChars: 48)
        result.similarTrap = Self.clip(similarTrap, maxChars: 48)
        result.examTip = Self.normalizeEmptyTip(Self.clip(examTip, maxChars: 40))
        result.nextPracticeAdvice = Self.clip(nextPracticeAdvice, maxChars: 40)

        // 思维漏洞若与「为什么错」高度重合，只保留更短的一句
        if Self.isNearDuplicate(result.thinkingBug, result.whyUserAnswerIsWrong) {
            result.thinkingBug = Self.firstSentence(result.thinkingBug, maxChars: 36)
        }
        if Self.isNearDuplicate(result.similarTrap, result.whyUserAnswerIsWrong)
            || Self.isNearDuplicate(result.similarTrap, result.thinkingBug) {
            result.similarTrap = Self.firstSentence(result.similarTrap, maxChars: 36)
            if Self.isNearDuplicate(result.similarTrap, result.whyUserAnswerIsWrong) {
                result.similarTrap = ""
            }
        }
        if Self.isNearDuplicate(result.whyCorrectAnswerIsRight, result.whyUserAnswerIsWrong) {
            result.whyCorrectAnswerIsRight = Self.firstSentence(result.whyCorrectAnswerIsRight, maxChars: 60)
        }
        if Self.isNearDuplicate(result.improvementSuggestion, result.nextPracticeAdvice) {
            result.nextPracticeAdvice = ""
        }
        return result
    }

    private static func clip(_ text: String, maxChars: Int) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        // 折叠多余空白
        let collapsed = trimmed
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        if Array(collapsed).count <= maxChars { return collapsed }
        let prefix = String(Array(collapsed).prefix(maxChars))
        // 尽量在句号/分号处截断
        if let idx = prefix.lastIndex(where: { "。；;！？!?,，".contains($0) }),
           idx > prefix.startIndex {
            return String(prefix[...idx]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return prefix.trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }

    private static func firstSentence(_ text: String, maxChars: Int) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let delimiters = CharacterSet(charactersIn: "。！？；!?;")
        let first = trimmed.components(separatedBy: delimiters)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty }) ?? trimmed
        return clip(first, maxChars: maxChars)
    }

    private static func normalizeEmptyTip(_ text: String) -> String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty || t == "无" || t == "无。" || t == "暂无" { return "" }
        return t
    }

    private static func isNearDuplicate(_ a: String, _ b: String) -> Bool {
        let left = AnalysisNormalizer.normalized(a)
        let right = AnalysisNormalizer.normalized(b)
        guard !left.isEmpty, !right.isEmpty else { return false }
        if left == right { return true }
        if left.count >= 8, right.contains(left) { return true }
        if right.count >= 8, left.contains(right) { return true }
        return AnalysisNormalizer.jaccardSimilarity(left, right) >= 0.72
    }
}
