import Foundation
import SwiftData

/// 错题记录。使用 SwiftData @Model 进行本地持久化。
///
/// CloudKit 兼容性要求：
/// - 不能使用 `@Attribute(.unique)`（CloudKit 不支持唯一约束；UUID 自身已具备唯一性）
/// - 所有非可选属性必须有默认值（init 已全部提供默认值）
/// - 避免直接持久化数组/字典等 transformable 字段；tags 以 JSON 字符串保存，
///   对外仍通过 `tags` 计算属性读写 `[String]`
/// - 不存内联大 blob，图片改为文件存储（imageFileName 指向 Application Support/Images/<uuid>.jpg），
///   只有小字符串走 CloudKit，图片字节留在各自设备本地。
@Model
final class QuestionRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    // 原始素材：只存文件名，实际图片由 ImageFileStorage 在本地 Application Support 管理
    var imageFileName: String?
    var ocrRawText: String = ""

    // 题目内容
    var questionStem: String = ""
    var optionA: String = ""
    var optionB: String = ""
    var optionC: String = ""
    var optionD: String = ""
    var optionE: String?

    // 作答信息
    var correctAnswer: String = ""
    var userAnswer: String = ""
    var userReason: String = ""

    // 分类信息（questionType / masteryStatus 存枚举 rawValue）
    var questionType: String = QuestionType.qita.rawValue
    var difficulty: Int = 3
    private var tagsJSON: String = "[]"

    // AI 分析结果
    var aiAnalysis: String = ""            // 原始/汇总文本（JSON 解析失败时保存原文）
    var errorType: String = ""
    var thinkingBug: String = ""
    var knowledgePoint: String = ""
    var whyCorrectAnswerIsRight: String = ""
    var whyUserAnswerIsWrong: String = ""
    var improvementSuggestion: String = ""
    var similarTrap: String = ""
    var nextPracticeAdvice: String = ""
    var solutionWalkthrough: String = ""
    var optionAnalysis: String = ""
    var examTip: String = ""

    // 选词填空文章来源溯源（候选列表以 JSON 字符串保存，兼容 CloudKit）
    var sourceTraceStatus: String = SourceTraceStatus.pending.rawValue
    var sourceTitle: String = ""
    var sourceURL: String = ""
    var sourceSiteName: String = ""
    var sourcePublishedAtText: String = ""
    var sourceConfidence: Double = 0
    var sourceEvidence: String = ""
    private var sourceCandidatesJSON: String = "[]"
    var sourceCheckedAt: Date?

    // 来源溯源 V2（证据产物以版本化 JSON 保存；只含元数据、短摘录与哈希）
    var sourceTraceSchemaVersion: Int = 1
    private var sourceTraceArtifactJSON: String = ""
    var sourceTracePipelineVersion: String = ""
    var sourceTraceUpdatedAt: Date?

    // 分析 V2（CloudKit 安全：非可选属性全部有默认值；复杂结构以版本化 JSON 字符串保存）
    var analysisSchemaVersion: Int = 1
    private var analysisV2JSON: String = ""
    var analysisStateRaw: String = "none"
    var analysisErrorCodeRaw: String = ""
    var analysisThinkingCodeRaw: String = ""
    var analysisCoreSummary: String = ""
    var analysisUpdatedAt: Date?
    var analysisJobStateRaw: String = "none"

    // 复盘信息
    var reviewCount: Int = 0
    var lastReviewedAt: Date?
    var nextReviewAt: Date?
    var masteryStatus: String = MasteryStatus.notReviewed.rawValue
    var reviewStage: Int = 0
    var reviewLapseCount: Int = 0

    init(
        id: UUID = UUID(),
        createdAt: Date = .now,
        updatedAt: Date = .now,
        imageFileName: String? = nil,
        ocrRawText: String = "",
        questionStem: String = "",
        optionA: String = "",
        optionB: String = "",
        optionC: String = "",
        optionD: String = "",
        optionE: String? = nil,
        correctAnswer: String = "",
        userAnswer: String = "",
        userReason: String = "",
        questionType: String = QuestionType.qita.rawValue,
        difficulty: Int = 3,
        tags: [String] = [],
        aiAnalysis: String = "",
        errorType: String = "",
        thinkingBug: String = "",
        knowledgePoint: String = "",
        whyCorrectAnswerIsRight: String = "",
        whyUserAnswerIsWrong: String = "",
        improvementSuggestion: String = "",
        similarTrap: String = "",
        nextPracticeAdvice: String = "",
        solutionWalkthrough: String = "",
        optionAnalysis: String = "",
        examTip: String = "",
        reviewCount: Int = 0,
        lastReviewedAt: Date? = nil,
        nextReviewAt: Date? = nil,
        masteryStatus: String = MasteryStatus.notReviewed.rawValue
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.imageFileName = imageFileName
        self.ocrRawText = ocrRawText
        self.questionStem = questionStem
        self.optionA = optionA
        self.optionB = optionB
        self.optionC = optionC
        self.optionD = optionD
        self.optionE = optionE
        self.correctAnswer = correctAnswer
        self.userAnswer = userAnswer
        self.userReason = userReason
        self.questionType = questionType
        self.difficulty = difficulty
        self.tags = tags
        self.aiAnalysis = aiAnalysis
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
        self.reviewCount = reviewCount
        self.lastReviewedAt = lastReviewedAt
        self.nextReviewAt = nextReviewAt
        self.masteryStatus = masteryStatus
    }
}

// MARK: - 便捷计算属性
extension QuestionRecord {
    var tags: [String] {
        get {
            guard let data = tagsJSON.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode([String].self, from: data) else {
                return []
            }
            return decoded
        }
        set {
            let cleanTags = newValue
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let uniqueTags = Array(NSOrderedSet(array: cleanTags)) as? [String] ?? cleanTags
            guard let data = try? JSONEncoder().encode(uniqueTags),
                  let encoded = String(data: data, encoding: .utf8) else {
                tagsJSON = "[]"
                return
            }
            tagsJSON = encoded
        }
    }

    var typeEnum: QuestionType {
        get { QuestionType(rawValue: questionType) ?? .qita }
        set { questionType = newValue.rawValue }
    }

    var masteryEnum: MasteryStatus {
        get { MasteryStatus(rawValue: masteryStatus) ?? .notReviewed }
        set { masteryStatus = newValue.rawValue }
    }

    var analysisJobState: AnalysisJobState {
        get { AnalysisJobState(rawValue: analysisJobStateRaw) ?? .none }
        set { analysisJobStateRaw = newValue.rawValue }
    }

    /// 题干摘要（用于列表展示）
    var stemSummary: String {
        let text = questionStem.isEmpty ? ocrRawText : questionStem
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 选项数组（非空的）
    var options: [(label: String, text: String)] {
        var result: [(String, String)] = [
            ("A", optionA), ("B", optionB), ("C", optionC), ("D", optionD)
        ]
        if let e = optionE, !e.trimmingCharacters(in: .whitespaces).isEmpty {
            result.append(("E", e))
        }
        return result.filter { !$0.1.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    /// 正确答案对应选项正文（用于溯源还原填空）；未填写时为 nil。
    var correctOptionText: String? {
        let key = correctAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return nil }
        let upper = key.uppercased()
        if let match = options.first(where: { $0.label == upper }) {
            let text = match.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        }
        return key
    }

    var hasAIAnalysis: Bool {
        !aiAnalysis.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !thinkingBug.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var sourceTraceResult: SourceTraceResult {
        let candidates: [SourceCandidate]
        if let data = sourceCandidatesJSON.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([SourceCandidate].self, from: data) {
            candidates = decoded
        } else {
            candidates = []
        }
        return SourceTraceResult(
            status: SourceTraceStatus(rawValue: sourceTraceStatus) ?? .pending,
            sourceTitle: sourceTitle,
            sourceURL: sourceURL,
            sourceSiteName: sourceSiteName,
            sourcePublishedAtText: sourcePublishedAtText,
            confidence: sourceConfidence,
            evidence: sourceEvidence,
            candidates: candidates,
            checkedAt: sourceCheckedAt
        )
    }

    func applySourceTrace(_ result: SourceTraceResult) {
        sourceTraceStatus = result.status.rawValue
        sourceTitle = result.sourceTitle
        sourceURL = result.sourceURL
        sourceSiteName = result.sourceSiteName
        sourcePublishedAtText = result.sourcePublishedAtText
        sourceConfidence = result.confidence
        sourceEvidence = result.evidence
        sourceCheckedAt = result.checkedAt
        if let data = try? JSONEncoder().encode(result.candidates),
           let json = String(data: data, encoding: .utf8) {
            sourceCandidatesJSON = json
        } else {
            sourceCandidatesJSON = "[]"
        }
        updatedAt = .now
    }

    /// 版本化 V2 分析（只读写 JSON 字符串，避免 CloudKit transformable 问题）。
    var analysisV2: AIAnalysisV2? {
        get {
            guard !analysisV2JSON.isEmpty,
                  let data = analysisV2JSON.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode(AIAnalysisV2.self, from: data) else {
                return nil
            }
            return decoded
        }
        set {
            if let newValue,
               let data = try? JSONEncoder().encode(newValue),
               let json = String(data: data, encoding: .utf8) {
                analysisV2JSON = json
            } else {
                analysisV2JSON = ""
            }
        }
    }

    /// V2 溯源产物（只读写 JSON 字符串，避免 CloudKit transformable）。
    var sourceTraceV2Artifact: SourceTraceArtifactV2? {
        get {
            guard !sourceTraceArtifactJSON.isEmpty,
                  let data = sourceTraceArtifactJSON.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode(SourceTraceArtifactV2.self, from: data) else {
                return nil
            }
            return decoded
        }
        set {
            if let newValue,
               let data = try? JSONEncoder().encode(newValue),
               let json = String(data: data, encoding: .utf8) {
                sourceTraceArtifactJSON = json
            } else {
                sourceTraceArtifactJSON = ""
            }
        }
    }

    /// 原子写入 V2 溯源产物；verified 写回 legacy confirmed，其余一律 unconfirmed。
    func applySourceTraceV2(_ artifact: SourceTraceArtifactV2) throws {
        let persistedArtifact = artifact.redactedForPersistence()
        try persistedArtifact.validatedForPersistence()
        sourceTraceV2Artifact = persistedArtifact
        sourceTraceSchemaVersion = 2
        sourceTracePipelineVersion = "v2.0.0"
        sourceTraceUpdatedAt = .now

        let selected = persistedArtifact.decision.selectedCandidateID
            .flatMap { id in persistedArtifact.candidates.first { $0.id == id } }
        if persistedArtifact.decision.resolution == .verifiedSource {
            applySourceTrace(SourceTraceResult(
                status: .confirmed,
                sourceTitle: selected?.title ?? "",
                sourceURL: selected?.finalURL ?? selected?.url ?? "",
                sourceSiteName: selected?.siteName ?? "",
                sourcePublishedAtText: selected?.publishedDateText ?? "",
                confidence: persistedArtifact.decision.confidence,
                evidence: "V2 已核验最可信来源页（证据见详情）。",
                checkedAt: .now
            ))
        } else {
            applySourceTrace(SourceTraceResult(
                status: .unconfirmed,
                sourceTitle: selected?.title ?? "",
                sourceURL: selected?.finalURL ?? selected?.url ?? "",
                sourceSiteName: selected?.siteName ?? "",
                sourcePublishedAtText: selected?.publishedDateText ?? "",
                confidence: persistedArtifact.decision.confidence,
                evidence: "V2 证据未闭合或未核验，保留为未确认。",
                checkedAt: .now
            ))
        }
        updatedAt = .now
    }

    func invalidateSourceTraceV2() {
        sourceTraceV2Artifact = nil
        sourceTraceSchemaVersion = 0
        sourceTracePipelineVersion = ""
        sourceTraceUpdatedAt = nil
        applySourceTrace(SourceTraceResult(status: .pending))
    }

    /// 原子写入 V2：JSON、稳定错因、核心摘要与时间戳一次写齐，并生成 V1 稳定投影。
    func applyAnalysisV2(_ analysis: AIAnalysisV2, metadata: AnalysisRequestMetadata) {
        analysisV2 = analysis
        analysisSchemaVersion = 2
        analysisStateRaw = "complete"
        analysisErrorCodeRaw = analysis.diagnosis.errorCode.rawValue
        analysisThinkingCodeRaw = analysis.diagnosis.thinkingCode.rawValue
        analysisCoreSummary = analysis.diagnosis.headline
        analysisUpdatedAt = .now
        // 稳定 V1 投影：关闭 V2 后旧界面仍可读
        errorType = analysis.diagnosis.errorCode.rawValue
        thinkingBug = analysis.diagnosis.thinkingCode.rawValue
        knowledgePoint = analysis.knowledgeTags.joined(separator: "、")
        updatedAt = .now
    }

    /// 应用编排结果：degraded 只持久化错误码，绝不覆盖旧的有效结果，也绝不持久化模型文本。
    func applyAnalysisOutcome(_ outcome: AnalysisOutcome) {
        switch outcome {
        case .valid(let analysis, let metadata):
            applyAnalysisV2(analysis, metadata: metadata)
        case .degraded(let errors, _):
            analysisStateRaw = "degraded"
            analysisErrorCodeRaw = errors.map(\.persistenceCode).joined(separator: ",")
            analysisUpdatedAt = .now
            updatedAt = .now
        case .cancelled:
            break
        }
    }

    /// 旧记录只读投影：V1 字段 → V2 结构，用于统计与详情展示兜底。
    var legacyAnalysisProjection: AIAnalysisV2 {
        let category = ErrorCategory.normalize(errorType)
        let thinking = ThinkingErrorCode(rawValue: thinkingBug) ?? .unknown
        let headline = nonEmpty(errorType) ?? nonEmpty(thinkingBug) ?? "待重新分析"
        var evidence: [String] = []
        if let knowledge = nonEmpty(knowledgePoint) {
            evidence.append(knowledge)
        }
        if let wrong = nonEmpty(whyUserAnswerIsWrong) {
            evidence.append(wrong)
        }
        return AIAnalysisV2(
            diagnosis: AnalysisDiagnosis(
                errorCode: category,
                thinkingCode: thinking,
                headline: headline,
                evidence: Array(evidence.prefix(2)),
                confidence: 0.5,
                missingInputs: []
            ),
            contrast: AnswerContrast(
                userChoice: userAnswer,
                correctChoice: correctAnswer,
                decisiveDifference: nonEmpty(whyCorrectAnswerIsRight) ?? ""
            ),
            solution: AnalysisSolution(
                key: nonEmpty(solutionWalkthrough) ?? "",
                steps: []
            ),
            actions: [],
            knowledgeTags: tags,
            trap: nonEmpty(similarTrap) ?? "",
            optionNotes: []
        )
    }

    /// 是否今日待复盘
    var isDueForReview: Bool {
        guard let next = nextReviewAt else { return masteryEnum != .mastered }
        return next <= .now
    }

    /// 将 AI 结果写回记录
    func apply(_ result: AIAnalysisResult, rawText: String) {
        errorType = result.errorType
        thinkingBug = result.thinkingBug
        knowledgePoint = result.knowledgePoint
        whyCorrectAnswerIsRight = result.whyCorrectAnswerIsRight
        whyUserAnswerIsWrong = result.whyUserAnswerIsWrong
        improvementSuggestion = result.improvementSuggestion
        similarTrap = result.similarTrap
        nextPracticeAdvice = result.nextPracticeAdvice
        solutionWalkthrough = result.solutionWalkthrough
        optionAnalysis = result.optionAnalysis
        examTip = result.examTip
        aiAnalysis = rawText
        updatedAt = .now
    }

    /// 读取本地图片字节
    func loadImageData() -> Data? {
        guard let name = imageFileName else { return nil }
        return ImageFileStorage.shared.loadData(named: name)
    }
}

private extension QuestionRecord {
    func nonEmpty(_ s: String) -> String? {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
