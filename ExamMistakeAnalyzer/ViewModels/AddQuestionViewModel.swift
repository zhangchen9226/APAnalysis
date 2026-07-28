import Foundation
import Combine

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

enum RecognitionState: Equatable {
    case pending
    case recognizing
    case recognized
    case failed(String)

    var isRecognized: Bool {
        if case .recognized = self { return true }
        return false
    }
}

struct BatchAnalysisSummary: Equatable {
    var successCount = 0
    var failureCount = 0
}

@MainActor
final class QuestionDraft: ObservableObject, Identifiable {
    let id = UUID()
    let image: PlatformImage

    @Published var ocrRawText = ""
    @Published var questionStem = ""
    @Published var optionA = ""
    @Published var optionB = ""
    @Published var optionC = ""
    @Published var optionD = ""
    @Published var optionE = ""
    @Published var questionType: QuestionType = .yuyan
    @Published var correctAnswer = ""
    @Published var userAnswer = ""
    @Published var userReason = ""
    @Published var difficulty = 3
    @Published var tags: [String] = []
    @Published var recognitionState: RecognitionState = .pending
    @Published var questionSubtype: QuestionSubtype?
    @Published var sourceTraceResult = SourceTraceResult(status: .pending)

    init(image: PlatformImage) {
        self.image = image
    }

    var hasQuestionStem: Bool {
        !questionStem.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func buildRecord() -> QuestionRecord {
        var fileName: String?
        if let data = PlatformImageBridge.jpegData(image, compressionQuality: 0.7) {
            fileName = ImageFileStorage.shared.save(data: data)
        }
        let record = QuestionRecord(
            imageFileName: fileName,
            ocrRawText: ocrRawText,
            questionStem: questionStem.trimmingCharacters(in: .whitespacesAndNewlines),
            optionA: optionA,
            optionB: optionB,
            optionC: optionC,
            optionD: optionD,
            optionE: optionE.isEmpty ? nil : optionE,
            correctAnswer: correctAnswer.uppercased(),
            userAnswer: userAnswer.uppercased(),
            userReason: userReason,
            questionType: questionType.rawValue,
            difficulty: difficulty,
            tags: tags
        )
        record.applySourceTrace(sourceTraceResult)
        return record
    }
}

/// 添加错题页面的状态机：图片 -> OCR -> 解析 -> 编辑 -> 保存 ->（可选）AI 分析。
@MainActor
final class AddQuestionViewModel: ObservableObject {

    typealias RecognizeText = (PlatformImage) async throws -> String
    typealias StructureQuestion = (String, AppSettings) async throws -> VisionOCRResult
    typealias AnalyzeQuestion = (QuestionRecord, AppSettings) async throws -> (AIAnalysisResult, String)
    typealias HasSearchConfiguration = (AppSettings) -> Bool
    typealias TraceSource = (String, [String], QuestionSubtype?, AppSettings) async throws -> SourceTraceResult

    @Published var drafts: [QuestionDraft] = []
    @Published var isRecognizingBatch = false
    @Published var recognitionProgress = 0
    @Published var isAnalyzing = false
    @Published var analysisProgress = 0
    @Published var errorMessage: String?

    private let recognizeText: RecognizeText
    private let structureQuestion: StructureQuestion
    private let analyzeQuestion: AnalyzeQuestion
    private let hasSearchConfiguration: HasSearchConfiguration
    private let traceSource: TraceSource
    private var draftSubscriptions: [UUID: AnyCancellable] = [:]

    init(
        recognizeText: @escaping RecognizeText = { image in
            try await OCRService().recognizeText(from: image)
        },
        structureQuestion: @escaping StructureQuestion = { text, settings in
            try await settings.makeDeepSeekService().structureQuestion(
                ocrText: text,
                model: settings.modelName
            )
        },
        hasSearchConfiguration: @escaping HasSearchConfiguration = { $0.hasBaiduSearchAPIKey },
        traceSource: @escaping TraceSource = { stem, options, subtype, settings in
            try await settings.makeSourceTracingService().trace(
                stem: stem,
                options: options,
                aiSubtype: subtype
            )
        },
        analyzeQuestion: @escaping AnalyzeQuestion = { record, settings in
            try await settings.makeDeepSeekService().analyzeQuestion(record: record)
        }
    ) {
        self.recognizeText = recognizeText
        self.structureQuestion = structureQuestion
        self.hasSearchConfiguration = hasSearchConfiguration
        self.traceSource = traceSource
        self.analyzeQuestion = analyzeQuestion
    }

    func addImages(_ images: [PlatformImage]) {
        let additions = images.map(QuestionDraft.init)
        for draft in additions {
            draftSubscriptions[draft.id] = draft.objectWillChange.sink { [weak self] _ in
                self?.objectWillChange.send()
            }
        }
        drafts.append(contentsOf: additions)
    }

    func addAndRecognize(_ images: [PlatformImage], settings: AppSettings) async {
        addImages(images)
        await recognizeAll(settings: settings)
    }

    var invalidDraftNumbers: [Int] {
        drafts.enumerated().compactMap { index, draft in
            draft.recognitionState.isRecognized && draft.hasQuestionStem ? nil : index + 1
        }
    }

    var canBatchAnalyze: Bool {
        !drafts.isEmpty && invalidDraftNumbers.isEmpty
    }

    var hasDraftsToRecognize: Bool {
        drafts.contains { !$0.recognitionState.isRecognized }
    }

    func recognizeAll(settings: AppSettings) async {
        guard !isRecognizingBatch else { return }
        isRecognizingBatch = true
        recognitionProgress = drafts.filter { $0.recognitionState.isRecognized }.count
        defer { isRecognizingBatch = false }

        for draft in drafts where !draft.recognitionState.isRecognized {
            await recognize(draft: draft, settings: settings)
            recognitionProgress += 1
        }
    }

    func recognize(draft: QuestionDraft, settings: AppSettings) async {
        draft.recognitionState = .recognizing
        do {
            let text = try await recognizeText(draft.image)
            draft.ocrRawText = text
            let result = try await structureQuestion(text, settings)
            draft.ocrRawText = result.rawText.isEmpty ? text : result.rawText
            draft.questionStem = result.stem.isEmpty ? draft.ocrRawText : result.stem
            draft.optionA = result.optionA
            draft.optionB = result.optionB
            draft.optionC = result.optionC
            draft.optionD = result.optionD
            draft.optionE = result.optionE ?? ""
            draft.questionSubtype = result.questionSubtype
            draft.recognitionState = .recognized
            await traceIfNeeded(draft: draft, settings: settings)
        } catch {
            draft.recognitionState = .failed(error.localizedDescription)
        }
    }

    private func traceIfNeeded(draft: QuestionDraft, settings: AppSettings) async {
        let options = [draft.optionA, draft.optionB, draft.optionC, draft.optionD, draft.optionE]
        guard draft.questionType == .yuyan,
              SourceTraceEngine.isCloze(
            stem: draft.questionStem,
            options: options,
            aiSubtype: draft.questionSubtype
        ) else {
            draft.sourceTraceResult = SourceTraceResult(status: .notApplicable, checkedAt: .now)
            return
        }
        guard hasSearchConfiguration(settings) else {
            draft.sourceTraceResult = SourceTraceResult(
                status: .missingConfiguration,
                evidence: "尚未配置百度千帆搜索 API Key。",
                checkedAt: .now
            )
            return
        }

        draft.sourceTraceResult = SourceTraceResult(status: .tracing)
        do {
            draft.sourceTraceResult = try await traceSource(
                draft.questionStem,
                options,
                draft.questionSubtype,
                settings
            )
        } catch SourceTracingError.assessmentFailed(let candidates) {
            draft.sourceTraceResult = SourceTraceResult(
                status: .unconfirmed,
                evidence: "已找到候选网页，但 AI 核验失败；可在详情页查看候选或稍后重试。",
                candidates: candidates,
                checkedAt: .now
            )
        } catch {
            draft.sourceTraceResult = SourceTraceResult(
                status: .failed,
                evidence: "溯源请求失败，可在题目详情页重试。",
                checkedAt: .now
            )
        }
    }

    func makeRecordsForSaving() -> [QuestionRecord]? {
        guard canBatchAnalyze else {
            errorMessage = invalidDraftNumbers.isEmpty
                ? "请先添加并识别题目图片"
                : "请先处理第 \(invalidDraftNumbers.map(String.init).joined(separator: "、")) 题"
            return nil
        }
        errorMessage = nil
        return drafts.map { $0.buildRecord() }
    }

    func analyze(
        records: [QuestionRecord],
        settings: AppSettings,
        storage: StorageService
    ) async -> BatchAnalysisSummary {
        isAnalyzing = true
        analysisProgress = 0
        var summary = BatchAnalysisSummary()
        defer { isAnalyzing = false }

        for record in records {
            do {
                let (result, raw) = try await analyzeQuestion(record, settings)
                record.apply(result, rawText: raw)
                storage.save()
                summary.successCount += 1
            } catch {
                summary.failureCount += 1
            }
            analysisProgress += 1
        }
        if summary.failureCount > 0 {
            errorMessage = "有 \(summary.failureCount) 道题分析失败，可在详情页重试"
        }
        return summary
    }

}
