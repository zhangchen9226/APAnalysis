import Foundation
import SwiftData

/// 错题记录的可序列化形式（DTO）。imageData 以 base64 字符串导出，方便整包迁移。
struct QuestionDTO: Codable {
    var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var imageBase64: String?
    var ocrRawText: String
    var questionStem: String
    var optionA: String
    var optionB: String
    var optionC: String
    var optionD: String
    var optionE: String?
    var correctAnswer: String
    var userAnswer: String
    var userReason: String
    var questionType: String
    var difficulty: Int
    var tags: [String]
    var aiAnalysis: String
    var errorType: String
    var thinkingBug: String
    var knowledgePoint: String
    var whyCorrectAnswerIsRight: String
    var whyUserAnswerIsWrong: String
    var improvementSuggestion: String
    var similarTrap: String
    var nextPracticeAdvice: String
    var solutionWalkthrough: String?
    var optionAnalysis: String?
    var examTip: String?
    var reviewCount: Int
    var lastReviewedAt: Date?
    var nextReviewAt: Date?
    var masteryStatus: String
    var reviewStage: Int?
    var reviewLapseCount: Int?
    var sourceTraceStatus: String?
    var sourceTitle: String?
    var sourceURL: String?
    var sourceSiteName: String?
    var sourcePublishedAtText: String?
    var sourceConfidence: Double?
    var sourceEvidence: String?
    var sourceCandidates: [SourceCandidate]?
    var sourceCheckedAt: Date?
    // V2 可选字段：旧 JSON 通过 decodeIfPresent 兼容
    var analysisSchemaVersion: Int?
    var analysisV2: AIAnalysisV2?
    var analysisStateRaw: String?
    var analysisUpdatedAt: Date?
    // 溯源 V2 可选字段（只含元数据、短摘录与哈希）
    var sourceTraceSchemaVersion: Int?
    var sourceTraceArtifactV2: SourceTraceArtifactV2?
    var sourceTracePipelineVersion: String?
    var sourceTraceUpdatedAt: Date?

    init(_ r: QuestionRecord) {
        id = r.id
        createdAt = r.createdAt
        updatedAt = r.updatedAt
        // 导出时把本地图片字节也带上（base64），方便迁移到其它设备
        imageBase64 = r.loadImageData()?.base64EncodedString()
        ocrRawText = r.ocrRawText
        questionStem = r.questionStem
        optionA = r.optionA
        optionB = r.optionB
        optionC = r.optionC
        optionD = r.optionD
        optionE = r.optionE
        correctAnswer = r.correctAnswer
        userAnswer = r.userAnswer
        userReason = r.userReason
        questionType = r.questionType
        difficulty = r.difficulty
        tags = r.tags
        // V2 记录不导出原始 AI 响应正文；旧 V1 记录保留其原有文本
        aiAnalysis = (r.analysisV2 == nil) ? r.aiAnalysis : ""
        errorType = r.errorType
        thinkingBug = r.thinkingBug
        knowledgePoint = r.knowledgePoint
        whyCorrectAnswerIsRight = r.whyCorrectAnswerIsRight
        whyUserAnswerIsWrong = r.whyUserAnswerIsWrong
        improvementSuggestion = r.improvementSuggestion
        similarTrap = r.similarTrap
        nextPracticeAdvice = r.nextPracticeAdvice
        solutionWalkthrough = r.solutionWalkthrough
        optionAnalysis = r.optionAnalysis
        examTip = r.examTip
        reviewCount = r.reviewCount
        lastReviewedAt = r.lastReviewedAt
        nextReviewAt = r.nextReviewAt
        masteryStatus = r.masteryStatus
        reviewStage = r.reviewStage
        reviewLapseCount = r.reviewLapseCount
        let source = r.sourceTraceResult
        sourceTraceStatus = source.status.rawValue
        sourceTitle = source.sourceTitle
        sourceURL = source.sourceURL
        sourceSiteName = source.sourceSiteName
        sourcePublishedAtText = source.sourcePublishedAtText
        sourceConfidence = source.confidence
        sourceEvidence = source.evidence
        sourceCandidates = source.candidates
        sourceCheckedAt = source.checkedAt
        analysisSchemaVersion = r.analysisV2 != nil ? r.analysisSchemaVersion : nil
        analysisV2 = r.analysisV2
        analysisStateRaw = r.analysisV2 != nil ? r.analysisStateRaw : nil
        analysisUpdatedAt = r.analysisUpdatedAt
        sourceTraceSchemaVersion = r.sourceTraceV2Artifact != nil ? r.sourceTraceSchemaVersion : nil
        sourceTraceArtifactV2 = r.sourceTraceV2Artifact
        sourceTracePipelineVersion = r.sourceTraceV2Artifact != nil ? r.sourceTracePipelineVersion : nil
        sourceTraceUpdatedAt = r.sourceTraceUpdatedAt
    }

    func toModel() -> QuestionRecord {
        // 导入时把 base64 图片落盘成本地文件，记录文件名到模型
        var fileName: String? = nil
        if let b64 = imageBase64, let data = Data(base64Encoded: b64) {
            fileName = ImageFileStorage.shared.save(data: data)
        }
        let record = QuestionRecord(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            imageFileName: fileName,
            ocrRawText: ocrRawText,
            questionStem: questionStem,
            optionA: optionA, optionB: optionB, optionC: optionC, optionD: optionD, optionE: optionE,
            correctAnswer: correctAnswer, userAnswer: userAnswer, userReason: userReason,
            questionType: questionType, difficulty: difficulty, tags: tags,
            aiAnalysis: aiAnalysis, errorType: errorType, thinkingBug: thinkingBug,
            knowledgePoint: knowledgePoint, whyCorrectAnswerIsRight: whyCorrectAnswerIsRight,
            whyUserAnswerIsWrong: whyUserAnswerIsWrong, improvementSuggestion: improvementSuggestion,
            similarTrap: similarTrap, nextPracticeAdvice: nextPracticeAdvice,
            solutionWalkthrough: solutionWalkthrough ?? "", optionAnalysis: optionAnalysis ?? "", examTip: examTip ?? "",
            reviewCount: reviewCount, lastReviewedAt: lastReviewedAt,
            nextReviewAt: nextReviewAt, masteryStatus: masteryStatus
        )
        record.reviewStage = reviewStage ?? 0
        record.reviewLapseCount = reviewLapseCount ?? 0
        if let status = sourceTraceStatus.flatMap(SourceTraceStatus.init(rawValue:)) {
            record.applySourceTrace(SourceTraceResult(
                status: status,
                sourceTitle: sourceTitle ?? "",
                sourceURL: sourceURL ?? "",
                sourceSiteName: sourceSiteName ?? "",
                sourcePublishedAtText: sourcePublishedAtText ?? "",
                confidence: sourceConfidence ?? 0,
                evidence: sourceEvidence ?? "",
                candidates: sourceCandidates ?? [],
                checkedAt: sourceCheckedAt
            ))
            record.updatedAt = updatedAt
        }
        if let v2 = analysisV2 {
            record.analysisV2 = v2
            record.analysisSchemaVersion = analysisSchemaVersion ?? 2
            record.analysisStateRaw = analysisStateRaw ?? "complete"
            record.analysisUpdatedAt = analysisUpdatedAt
        }
        if let artifact = sourceTraceArtifactV2 {
            try? record.applySourceTraceV2(artifact)
            record.sourceTraceUpdatedAt = sourceTraceUpdatedAt
        }
        return record
    }
}

enum ExportImportError: LocalizedError {
    case encodeFailed
    case decodeFailed(String)
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .encodeFailed: return "导出失败：无法编码数据"
        case .decodeFailed(let m): return "导入失败：\(m)"
        case .writeFailed(let m): return "写入文件失败：\(m)"
        }
    }
}

// MARK: - 申论 V2 备份 DTO

struct ShenlunArticleDTO: Codable {
    var id: UUID
    var articleURL: String
    var bodyFingerprint: String
    var stateRaw: String
    var pipelineVersion: String
    var analyzedAt: Date?
    var acceptedCount: Int
    var rejectedCount: Int

    init(_ record: ShenlunArticleAnalysisRecord) {
        id = record.id
        articleURL = record.articleURL
        bodyFingerprint = record.bodyFingerprint
        stateRaw = record.stateRaw
        pipelineVersion = record.pipelineVersion
        analyzedAt = record.analyzedAt
        acceptedCount = record.acceptedCount
        rejectedCount = record.rejectedCount
    }

    func toModel() -> ShenlunArticleAnalysisRecord {
        ShenlunArticleAnalysisRecord(
            id: id,
            articleURL: articleURL,
            bodyFingerprint: bodyFingerprint,
            stateRaw: stateRaw,
            pipelineVersion: pipelineVersion,
            analyzedAt: analyzedAt,
            acceptedCount: acceptedCount,
            rejectedCount: rejectedCount
        )
    }
}

struct ShenlunMaterialDTO: Codable {
    var id: UUID
    var sourceURL: String
    var sourceTitle: String
    var sourceDate: String
    var categoryRaw: String
    var themeIDs: [String]
    var roleRaw: String
    var positionRaw: String
    var itemText: String
    var usageInstruction: String
    var sourceExcerpt: String
    var paragraphIndex: Int
    var utf16Location: Int
    var utf16Length: Int
    var semanticKey: String
    var groupKey: String
    var priority: Int
    var isFeatured: Bool
    var articleFingerprint: String
    var createdAt: Date

    init(_ record: ShenlunMaterialRecord) {
        id = record.id
        sourceURL = record.sourceURL
        sourceTitle = record.sourceTitle
        sourceDate = record.sourceDate
        categoryRaw = record.categoryRaw
        themeIDs = record.themeIDs
        roleRaw = record.roleRaw
        positionRaw = record.positionRaw
        itemText = record.itemText
        usageInstruction = record.usageInstruction
        sourceExcerpt = record.sourceExcerpt
        paragraphIndex = record.paragraphIndex
        utf16Location = record.utf16Location
        utf16Length = record.utf16Length
        semanticKey = record.semanticKey
        groupKey = record.groupKey
        priority = record.priority
        isFeatured = record.isFeatured
        articleFingerprint = record.articleFingerprint
        createdAt = record.createdAt
    }

    func toModel() -> ShenlunMaterialRecord {
        ShenlunMaterialRecord(
            id: id,
            sourceURL: sourceURL,
            sourceTitle: sourceTitle,
            sourceDate: sourceDate,
            categoryRaw: categoryRaw,
            themeIDs: themeIDs,
            roleRaw: roleRaw,
            positionRaw: positionRaw,
            itemText: itemText,
            usageInstruction: usageInstruction,
            sourceExcerpt: sourceExcerpt,
            paragraphIndex: paragraphIndex,
            utf16Location: utf16Location,
            utf16Length: utf16Length,
            semanticKey: semanticKey,
            groupKey: groupKey,
            priority: priority,
            isFeatured: isFeatured,
            articleFingerprint: articleFingerprint,
            createdAt: createdAt
        )
    }
}

struct StudyEventDTO: Codable {
    var id: UUID
    var kindRaw: String
    var occurredAt: Date
    var module: String
    var sourceID: String
    var planTaskKey: String?
    var attemptedCount: Int
    var correctCount: Int
    var durationSeconds: Int
    var outcomeRaw: String
    var metadata: [String: String]

    init(_ record: StudyEventRecord) {
        id = record.id
        kindRaw = record.kindRaw
        occurredAt = record.occurredAt
        module = record.module
        sourceID = record.sourceID
        planTaskKey = record.planTaskKey
        attemptedCount = record.attemptedCount
        correctCount = record.correctCount
        durationSeconds = record.durationSeconds
        outcomeRaw = record.outcomeRaw
        metadata = record.metadata
    }

    func toModel() -> StudyEventRecord {
        StudyEventRecord(
            id: id,
            kind: StudyEventKind(rawValue: kindRaw) ?? .review,
            occurredAt: occurredAt,
            module: module,
            sourceID: sourceID,
            planTaskKey: planTaskKey,
            attemptedCount: attemptedCount,
            correctCount: correctCount,
            durationSeconds: durationSeconds,
            outcome: outcomeRaw,
            metadata: metadata
        )
    }
}

struct ShenlunPracticeDTO: Codable {
    var id: UUID
    var taskRequirement: String
    var annotations: [ShenlunMaterialAnnotation]
    var candidatePoints: [ShenlunCandidatePoint]
    var drafts: [ShenlunDraftVersion]
    var feedback: ShenlunFeedbackV2?
    var answerDraft: String?
    var isSubmitted: Bool?
    var submittedAt: Date?
    var createdAt: Date
    var updatedAt: Date

    init(_ record: ShenlunPracticeRecord) {
        id = record.id
        taskRequirement = record.taskRequirement
        annotations = record.annotations
        candidatePoints = record.candidatePoints
        drafts = record.drafts
        feedback = record.feedback
        answerDraft = record.answerDraft
        isSubmitted = record.isSubmitted
        submittedAt = record.submittedAt
        createdAt = record.createdAt
        updatedAt = record.updatedAt
    }

    func toModel() -> ShenlunPracticeRecord {
        ShenlunPracticeRecord(
            id: id,
            taskRequirement: taskRequirement,
            annotations: annotations,
            candidatePoints: candidatePoints,
            drafts: drafts,
            feedback: feedback,
            answerDraft: answerDraft ?? "",
            isSubmitted: isSubmitted ?? false,
            submittedAt: submittedAt,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

struct ExamPaperReviewDTO: Codable {
    var id: UUID
    var paperName: String
    var examType: String
    var dateTaken: Date
    var totalScore: Int
    var totalTimeMinutes: Int
    var moduleEntries: [ExamPaperModuleEntry]
    var knowledgeGapCount: Int
    var methodUnfamiliarCount: Int
    var carelessCount: Int
    var timeShortageCount: Int
    var notes: String
    var nextAccuracyTarget: Double
    var nextTimeTargetSecondsPerQuestion: Double
    var linkedQuestionIDs: [UUID]
    var createdAt: Date

    init(_ record: ExamPaperReview) {
        id = record.id
        paperName = record.paperName
        examType = record.examType
        dateTaken = record.dateTaken
        totalScore = record.totalScore
        totalTimeMinutes = record.totalTimeMinutes
        moduleEntries = record.moduleEntries
        knowledgeGapCount = record.knowledgeGapCount
        methodUnfamiliarCount = record.methodUnfamiliarCount
        carelessCount = record.carelessCount
        timeShortageCount = record.timeShortageCount
        notes = record.notes
        nextAccuracyTarget = record.nextAccuracyTarget
        nextTimeTargetSecondsPerQuestion = record.nextTimeTargetSecondsPerQuestion
        linkedQuestionIDs = record.linkedQuestionIDs
        createdAt = record.createdAt
    }

    func toModel() -> ExamPaperReview {
        ExamPaperReview(
            id: id,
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
            nextTimeTargetSecondsPerQuestion: nextTimeTargetSecondsPerQuestion,
            linkedQuestionIDs: linkedQuestionIDs,
            createdAt: createdAt
        )
    }
}

struct AppUserStateDTO: Codable {
    var politicalTheoryCompletedItemIDs: [String]
    var studyCardNextReviewDates: [String: Date]

    static func capture(from defaults: UserDefaults = .standard) -> AppUserStateDTO {
        let completed = defaults.stringArray(forKey: "political_theory_completed_items") ?? []
        let dates: [String: Date]
        if let data = defaults.data(forKey: "study_card_next_review_dates"),
           let decoded = try? JSONDecoder().decode([String: Date].self, from: data) {
            dates = decoded
        } else {
            dates = [:]
        }
        return AppUserStateDTO(
            politicalTheoryCompletedItemIDs: Array(Set(completed)).sorted(),
            studyCardNextReviewDates: dates
        )
    }

    func restore(into defaults: UserDefaults = .standard) {
        let existingCompleted = Set(
            defaults.stringArray(forKey: "political_theory_completed_items") ?? []
        )
        defaults.set(
            Array(existingCompleted.union(politicalTheoryCompletedItemIDs)).sorted(),
            forKey: "political_theory_completed_items"
        )

        var mergedDates: [String: Date] = [:]
        if let data = defaults.data(forKey: "study_card_next_review_dates"),
           let decoded = try? JSONDecoder().decode([String: Date].self, from: data) {
            mergedDates = decoded
        }
        for (cardID, date) in studyCardNextReviewDates {
            mergedDates[cardID] = max(mergedDates[cardID] ?? date, date)
        }
        if let data = try? JSONEncoder().encode(mergedDates) {
            defaults.set(data, forKey: "study_card_next_review_dates")
        }
        NotificationCenter.default.post(name: .learningDataDidChange, object: nil)
    }
}

/// 版本化备份容器：只含用户数据与进度，不含密钥、原始 AI 响应、内置全文与音频。
struct AppBackupDTO: Codable {
    var version: Int = 2
    var exportedAt: Date
    var questions: [QuestionDTO]
    var shenlunArticles: [ShenlunArticleDTO]?
    var shenlunMaterials: [ShenlunMaterialDTO]?
    var shenlunPractices: [ShenlunPracticeDTO]?
    var studyEvents: [StudyEventDTO]?
    var paperReviews: [ExamPaperReviewDTO]?
    var userState: AppUserStateDTO?
}

/// 负责把错题导出为 JSON 文件 / 从 JSON 文件导入。
@MainActor
final class ExportImportService {
    let storage: StorageService

    init(storage: StorageService) {
        self.storage = storage
    }

    /// 导出全部错题为 JSON，返回临时文件 URL（供分享 sheet 使用）
    func exportToFile() throws -> URL {
        let data = try Self.export(storage.fetchAll())
        let filename = "错题导出_\(Self.timestamp()).json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw ExportImportError.writeFailed(error.localizedDescription)
        }
        return url
    }

    /// 编码一组记录为 JSON 数据（测试与导出共用）。
    static func export(_ records: [QuestionRecord]) throws -> Data {
        let dtos = records.map(QuestionDTO.init)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(dtos) else {
            throw ExportImportError.encodeFailed
        }
        return data
    }

    /// 申论 V2 备份（不含内置文章正文）。
    static func exportShenlun(
        articles: [ShenlunArticleAnalysisRecord],
        materials: [ShenlunMaterialRecord]
    ) throws -> Data {
        struct Container: Encodable {
            var articles: [ShenlunArticleDTO]
            var materials: [ShenlunMaterialDTO]
        }
        let container = Container(
            articles: articles.map(ShenlunArticleDTO.init),
            materials: materials.map(ShenlunMaterialDTO.init)
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(container) else {
            throw ExportImportError.encodeFailed
        }
        return data
    }

    /// 学习事件备份。
    static func exportStudyEvents(_ events: [StudyEventRecord]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(events.map(StudyEventDTO.init)) else {
            throw ExportImportError.encodeFailed
        }
        return data
    }

    // MARK: - 版本化备份 V2

    func exportBackupV2() throws -> Data {
        let questions = try storage.context.fetch(FetchDescriptor<QuestionRecord>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        ))
        let shenlunArticles = try storage.context.fetch(FetchDescriptor<ShenlunArticleAnalysisRecord>())
        let shenlunMaterials = try storage.context.fetch(FetchDescriptor<ShenlunMaterialRecord>())
        let shenlunPractices = try storage.context.fetch(FetchDescriptor<ShenlunPracticeRecord>())
        let studyEvents = try storage.context.fetch(FetchDescriptor<StudyEventRecord>())
        let paperReviews = try storage.context.fetch(FetchDescriptor<ExamPaperReview>())

        let backup = AppBackupDTO(
            exportedAt: .now,
            questions: questions.map(QuestionDTO.init),
            shenlunArticles: shenlunArticles.map(ShenlunArticleDTO.init),
            shenlunMaterials: shenlunMaterials.map(ShenlunMaterialDTO.init),
            shenlunPractices: shenlunPractices.map(ShenlunPracticeDTO.init),
            studyEvents: studyEvents.map(StudyEventDTO.init),
            paperReviews: paperReviews.map(ExamPaperReviewDTO.init),
            userState: AppUserStateDTO.capture()
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(backup) else {
            throw ExportImportError.encodeFailed
        }
        return data
    }

    func exportBackupV2ToFile() throws -> URL {
        let data = try exportBackupV2()
        let filename = "公考学习备份_\(Self.timestamp()).json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw ExportImportError.writeFailed(error.localizedDescription)
        }
        return url
    }

    /// 导入：兼容旧版顶层 [QuestionDTO] 与新版 AppBackupDTO；
    /// 解码先于插入，任何损坏分区都不会产生部分记录。
    @discardableResult
    func importBackupV2(_ data: Data) throws -> Int {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let legacy = try? decoder.decode([QuestionDTO].self, from: data) {
            return try importQuestionDTOs(legacy)
        }

        guard let backup = try? decoder.decode(AppBackupDTO.self, from: data) else {
            throw ExportImportError.decodeFailed("备份 JSON 格式不正确")
        }
        guard backup.version == 2 else {
            throw ExportImportError.decodeFailed("不支持的备份版本 \(backup.version)")
        }
        try validateQuestions(backup.questions)

        var existingIDs = Set(try storage.context.fetch(FetchDescriptor<QuestionRecord>()).map(\.id))
        var articleIDs = Set(try storage.context.fetch(FetchDescriptor<ShenlunArticleAnalysisRecord>()).map(\.id))
        var materialIDs = Set(try storage.context.fetch(FetchDescriptor<ShenlunMaterialRecord>()).map(\.id))
        var practiceIDs = Set(try storage.context.fetch(FetchDescriptor<ShenlunPracticeRecord>()).map(\.id))
        var eventIDs = Set(try storage.context.fetch(FetchDescriptor<StudyEventRecord>()).map(\.id))
        var paperIDs = Set(try storage.context.fetch(FetchDescriptor<ExamPaperReview>()).map(\.id))
        var added = 0
        var createdImageFiles: [String] = []
        for dto in backup.questions {
            guard existingIDs.insert(dto.id).inserted else { continue }
            let record = dto.toModel()
            if let file = record.imageFileName { createdImageFiles.append(file) }
            storage.context.insert(record)
            added += 1
        }
        for dto in backup.shenlunArticles ?? [] {
            guard articleIDs.insert(dto.id).inserted else { continue }
            storage.context.insert(dto.toModel())
        }
        for dto in backup.shenlunMaterials ?? [] {
            guard materialIDs.insert(dto.id).inserted else { continue }
            storage.context.insert(dto.toModel())
        }
        for dto in backup.shenlunPractices ?? [] {
            guard practiceIDs.insert(dto.id).inserted else { continue }
            storage.context.insert(dto.toModel())
        }
        for dto in backup.studyEvents ?? [] {
            guard eventIDs.insert(dto.id).inserted else { continue }
            storage.context.insert(dto.toModel())
        }
        for dto in backup.paperReviews ?? [] {
            guard paperIDs.insert(dto.id).inserted else { continue }
            storage.context.insert(dto.toModel())
        }
        do {
            try storage.context.save()
        } catch {
            storage.context.rollback()
            createdImageFiles.forEach { _ = ImageFileStorage.shared.delete(named: $0) }
            throw ExportImportError.decodeFailed(error.localizedDescription)
        }
        backup.userState?.restore()
        return added
    }

    private func importQuestionDTOs(_ dtos: [QuestionDTO]) throws -> Int {
        try validateQuestions(dtos)
        var existingIDs = Set(try storage.context.fetch(FetchDescriptor<QuestionRecord>()).map(\.id))
        var added = 0
        var createdImageFiles: [String] = []
        for dto in dtos {
            guard existingIDs.insert(dto.id).inserted else { continue }
            let record = dto.toModel()
            if let file = record.imageFileName { createdImageFiles.append(file) }
            storage.context.insert(record)
            added += 1
        }
        do {
            try storage.context.save()
        } catch {
            storage.context.rollback()
            createdImageFiles.forEach { _ = ImageFileStorage.shared.delete(named: $0) }
            throw ExportImportError.decodeFailed(error.localizedDescription)
        }
        return added
    }

    private func validateQuestions(_ dtos: [QuestionDTO]) throws {
        for dto in dtos {
            if let version = dto.analysisSchemaVersion, version != 1 && version != 2 {
                throw ExportImportError.decodeFailed("错题 \(dto.id) 使用不支持的分析版本 \(version)")
            }
            if let artifact = dto.sourceTraceArtifactV2 {
                do {
                    try artifact.validatedForPersistence()
                } catch {
                    throw ExportImportError.decodeFailed("错题 \(dto.id) 的溯源证据无效")
                }
            }
        }
    }

    /// 从 JSON 文件导入。重复 id 跳过，返回新增条数。
    @discardableResult
    func importFromFile(_ url: URL) throws -> Int {
        let needsAccess = url.startAccessingSecurityScopedResource()
        defer { if needsAccess { url.stopAccessingSecurityScopedResource() } }

        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw ExportImportError.decodeFailed(error.localizedDescription)
        }

        return try importBackupV2(data)
    }

    private static func timestamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd_HHmmss"
        return f.string(from: .now)
    }
}
