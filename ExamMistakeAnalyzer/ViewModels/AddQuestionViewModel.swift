import Foundation
import Combine

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// 添加错题页面的状态机：图片 -> OCR -> 解析 -> 编辑 -> 保存 ->（可选）AI 分析。
@MainActor
final class AddQuestionViewModel: ObservableObject {

    // 图片
    @Published var image: PlatformImage?

    // OCR
    @Published var ocrRawText: String = ""
    @Published var isRecognizing = false
    @Published var isAIRecognizing = false

    // 可编辑字段
    @Published var questionStem: String = ""
    @Published var optionA: String = ""
    @Published var optionB: String = ""
    @Published var optionC: String = ""
    @Published var optionD: String = ""
    @Published var optionE: String = ""
    @Published var questionType: QuestionType = .yuyan
    @Published var correctAnswer: String = ""
    @Published var userAnswer: String = ""
    @Published var userReason: String = ""
    @Published var difficulty: Int = 3
    @Published var tags: [String] = []

    // AI
    @Published var isAnalyzing = false

    // 错误提示
    @Published var errorMessage: String?

    private let ocrService = OCRService()

    var canSave: Bool {
        !questionStem.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !ocrRawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - OCR
    func runOCR() async {
        guard let image else { return }
        isRecognizing = true
        errorMessage = nil
        defer { isRecognizing = false }
        do {
            let text = try await ocrService.recognizeText(from: image)
            ocrRawText = text
            applyParse(OCRParser.parse(text))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 智能识别：本地 Vision 先把图片转成文字，再交给 DeepSeek 文本模型整理、拆分题干与选项。
    /// 这样既绕开 DeepSeek 不支持图片的限制，又比纯正则拆分准得多。需联网 + API Key。
    func runSmartRecognize(settings: AppSettings) async {
        guard settings.hasAPIKey else {
            errorMessage = DeepSeekError.missingAPIKey.errorDescription
            return
        }
        isAIRecognizing = true
        errorMessage = nil
        defer { isAIRecognizing = false }

        // 1) 若还没有文字，先用本地 Vision 识别图片
        if ocrRawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard let image else {
                errorMessage = "请先选择图片或输入文字"
                return
            }
            do {
                ocrRawText = try await ocrService.recognizeText(from: image)
            } catch {
                errorMessage = error.localizedDescription
                return
            }
        }
        guard !ocrRawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = "没有可整理的文字"
            return
        }

        // 2) 交给 DeepSeek 文本模型整理拆分
        do {
            let service = settings.makeDeepSeekService()
            let result = try await service.structureQuestion(ocrText: ocrRawText, model: settings.modelName)
            if !result.rawText.isEmpty { ocrRawText = result.rawText }
            questionStem = result.stem.isEmpty ? ocrRawText : result.stem
            optionA = result.optionA
            optionB = result.optionB
            optionC = result.optionC
            optionD = result.optionD
            optionE = result.optionE ?? ""
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 用户手动点「重新解析」时，对当前 OCR 文本重新拆分
    func reparse() {
        applyParse(OCRParser.parse(ocrRawText))
    }

    private func applyParse(_ parsed: ParsedQuestion) {
        // 解析成功就填充；失败则只填题干（其余留空，让用户手动输入）
        questionStem = parsed.stem.isEmpty ? ocrRawText : parsed.stem
        if parsed.isUsable {
            optionA = parsed.optionA
            optionB = parsed.optionB
            optionC = parsed.optionC
            optionD = parsed.optionD
            optionE = parsed.optionE ?? ""
        }
    }

    // MARK: - 标签
    func addTag(_ raw: String) {
        let tag = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tag.isEmpty, !tags.contains(tag) else { return }
        tags.append(tag)
    }

    func removeTag(_ tag: String) {
        tags.removeAll { $0 == tag }
    }

    // MARK: - 构建记录
    func buildRecord() -> QuestionRecord {
        // 图片落盘到本地，记录只存文件名
        var fileName: String? = nil
        if let img = image, let data = PlatformImageBridge.jpegData(img, compressionQuality: 0.7) {
            fileName = ImageFileStorage.shared.save(data: data)
        }
        return QuestionRecord(
            imageFileName: fileName,
            ocrRawText: ocrRawText,
            questionStem: questionStem.trimmingCharacters(in: .whitespacesAndNewlines),
            optionA: optionA, optionB: optionB, optionC: optionC, optionD: optionD,
            optionE: optionE.isEmpty ? nil : optionE,
            correctAnswer: correctAnswer.uppercased(),
            userAnswer: userAnswer.uppercased(),
            userReason: userReason,
            questionType: questionType.rawValue,
            difficulty: difficulty,
            tags: tags
        )
    }

    /// 保存并返回记录（由 View 负责 insert 到 context）
    func makeRecordForSaving() -> QuestionRecord? {
        guard canSave else {
            errorMessage = "请至少填写题干内容"
            return nil
        }
        return buildRecord()
    }

    /// 对已保存记录执行 AI 分析（失败不影响已保存的错题）
    func analyze(record: QuestionRecord, settings: AppSettings, storage: StorageService) async {
        guard settings.hasAPIKey else {
            errorMessage = DeepSeekError.missingAPIKey.errorDescription
            return
        }
        isAnalyzing = true
        defer { isAnalyzing = false }
        do {
            let service = settings.makeDeepSeekService()
            let (result, raw) = try await service.analyzeQuestion(record: record)
            record.apply(result, rawText: raw)
            storage.save()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func reset() {
        image = nil
        ocrRawText = ""
        questionStem = ""
        optionA = ""; optionB = ""; optionC = ""; optionD = ""; optionE = ""
        questionType = .yuyan
        correctAnswer = ""; userAnswer = ""; userReason = ""
        difficulty = 3
        tags = []
        errorMessage = nil
    }
}
