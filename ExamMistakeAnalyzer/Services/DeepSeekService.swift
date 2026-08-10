import Foundation
import os

enum DeepSeekError: LocalizedError {
    case missingAPIKey
    case invalidURL
    case httpError(Int, String)
    case emptyResponse
    case decodingFailed(String)
    case imageNotSupported(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "尚未配置 DeepSeek API Key，请前往设置页填写。"
        case .invalidURL:
            return "API 地址无效。"
        case .httpError(let code, let body):
            return "请求失败（HTTP \(code)）：\(body)"
        case .emptyResponse:
            return "AI 没有返回任何内容。"
        case .decodingFailed(let msg):
            return "返回内容解析失败：\(msg)"
        case .imageNotSupported(let model):
            return "当前「识图模型」(\(model)) 不支持图片输入。\n请使用默认的 Vision OCR + DeepSeek 文本整理流程。"
        }
    }
}

/// 兼容 OpenAI Chat Completions 风格的 DeepSeek 封装。
final class DeepSeekService {

    private let apiKey: String
    private let model: String
    private let baseURL: String
    private let session: URLSession
    private let logger = Logger(
        subsystem: "com.zhangchen.apanalysis",
        category: "DeepSeekAnalysisV2"
    )

    init(apiKey: String,
         model: String = "deepseek-chat",
         baseURL: String = "https://api.deepseek.com/v1/chat/completions",
         session: URLSession = .shared) {
        self.apiKey = apiKey
        self.model = model
        self.baseURL = baseURL
        self.session = session
    }

    /// 分析一条错题。返回结构化结果；若 JSON 解析失败，错误信息中带回原始文本由调用方决定如何保存。
    /// - Returns: (结构化结果, AI 返回的原始文本)
    @MainActor
    func analyzeQuestion(record: QuestionRecord) async throws -> (result: AIAnalysisResult, rawText: String) {
        guard !apiKey.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw DeepSeekError.missingAPIKey
        }
        guard let url = URL(string: baseURL) else {
            throw DeepSeekError.invalidURL
        }

        let body = ChatRequest(
            model: model,
            messages: [
                .init(role: "system", content: PromptBuilder.systemPrompt),
                .init(role: "user", content: PromptBuilder.userPrompt(for: record))
            ],
            temperature: 0.15,
            response_format: .init(type: "json_object"),
            max_tokens: 900
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)

        guard let http = response as? HTTPURLResponse else {
            throw DeepSeekError.emptyResponse
        }
        guard (200...299).contains(http.statusCode) else {
            let bodyText = String(data: data, encoding: .utf8) ?? ""
            throw DeepSeekError.httpError(http.statusCode, bodyText)
        }

        let chatResponse = try JSONDecoder().decode(ChatResponse.self, from: data)
        guard let content = chatResponse.choices.first?.message.content,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DeepSeekError.emptyResponse
        }

        // 容错解析：先尝试 JSON，失败则返回空结构 + 原文（调用方将原文保存为 aiAnalysis）
        let parsed = Self.parseJSON(from: content) ?? AIAnalysisResult()
        // 长度裁剪 + 跨字段近重复收敛，避免模型偶发又长又绕
        let result = parsed.compacted()
        return (result, content)
    }

    // ponytail: shared helper for "system + user → markdown text" calls; avoids duplicating HTTP boilerplate
    private func freeformChat(system: String, user: String, temperature: Double = 0.3, timeout: TimeInterval = 120, responseFormat: ChatRequest.ResponseFormat? = nil) async throws -> String {
        guard !apiKey.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw DeepSeekError.missingAPIKey
        }
        guard let url = URL(string: baseURL) else {
            throw DeepSeekError.invalidURL
        }
        let body = ChatRequest(
            model: model,
            messages: [
                .init(role: "system", content: system),
                .init(role: "user", content: user)
            ],
            temperature: temperature,
            response_format: responseFormat
        )
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw DeepSeekError.emptyResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw DeepSeekError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        let chatResponse = try JSONDecoder().decode(ChatResponse.self, from: data)
        guard let content = chatResponse.choices.first?.message.content,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DeepSeekError.emptyResponse
        }
        return content
    }

    /// 阶段性复盘：将一段时间的错题数据汇总发给 AI，生成综合分析报告。
    func generatePeriodicReport(summary: String) async throws -> String {
        try await freeformChat(
            system: """
            你是一个专业的公考行测辅导老师，正在为一位考生做阶段性错题复盘分析。
            下面会给你这位考生在一段时间内的错题汇总数据（包括各题型错题数、高频错误类型、高频思维漏洞、各题的知识点等）。

            请你根据这些数据，撰写一份全面的阶段性复盘报告，包含以下内容：

            1. **总体评估**：这段时间的学习状态总结，错题量的变化趋势
            2. **薄弱环节分析**：哪些题型、哪些知识点是最薄弱的，需要重点攻克
            3. **错误模式诊断**：考生反复犯的错误类型是什么，背后的根本原因是什么
            4. **思维漏洞追踪**：思维习惯上有哪些顽固的问题，是否有改善
            5. **进步与亮点**：如果有数据显示进步的地方，要指出来鼓励
            6. **针对性训练计划**：根据薄弱环节，给出具体的、可执行的训练建议，包括每天练什么、练多少、怎么练
            7. **应试策略建议**：考场上的时间分配、做题顺序、取舍策略

            请用清晰的结构化格式输出，使用 markdown 格式，便于阅读。语气要像一个耐心的老师对学生说话。
            """,
            user: summary
        )
    }

    /// 薄弱专项训练：根据考生薄弱环节，AI 出模拟练习题。
    func generatePracticeQuestions(weaknessSummary: String) async throws -> String {
        try await freeformChat(
            system: """
            你是一个专业的公考行测命题老师，擅长针对考生的薄弱环节出针对性练习题。
            下面会给你一位考生的薄弱环节分析数据（高频错误知识点、错误类型、思维漏洞等）。

            请你根据这些薄弱环节，出 5 道有针对性的模拟练习题。要求：

            1. 每道题必须对应考生的一个薄弱知识点，在题目前标注【针对薄弱点：xxx】
            2. 题目难度适中，贴近真实公考行测风格
            3. 每道题包含：题干、A/B/C/D 四个选项
            4. 题目后面给出：正确答案、详细解析、解题技巧
            5. 在干扰选项中故意设置考生容易踩的陷阱（基于其历史错误模式），并在解析中点明

            请用清晰的 markdown 格式输出，每道题之间用分隔线隔开。
            """,
            user: weaknessSummary,
            temperature: 0.7  // ponytail: higher temp for题目多样性
        )
    }

    /// 将人民锐评文章整理成可直接复用的申论写作素材模块。
    func generateShenlunMaterials(title: String, articles: [OpinionArticle]) async throws -> ShenlunMaterialAnalysis {
        let source = articles.map { article in
            """
            标题：\(article.title)
            日期：\(article.date)
            链接：\(article.url)
            正文摘录：\(String(article.content.prefix(900)))
            """
        }.joined(separator: "\n\n---\n\n")

        let content = try await freeformChat(
            system: """
            你是公务员考试申论写作教练。请把给定的人民网评论文章整理为可模块化复用的申论素材。

            只返回 JSON 对象，不要 markdown，不要额外解释。格式：
            {
              "countermeasures": [{"text": "对策表述", "usage": "适用主题/用法", "sourceTitle": "来源标题", "sourceURL": "来源链接"}],
              "standardSentences": [{"text": "规范句子", "usage": "适用位置，如开头/过渡/结尾/分论点", "sourceTitle": "来源标题", "sourceURL": "来源链接"}],
              "examples": [{"text": "可利用的案例事实", "usage": "可论证的观点", "sourceTitle": "来源标题", "sourceURL": "来源链接"}],
              "templates": [{"text": "模板化表达或论证框架", "usage": "套用方式", "sourceTitle": "来源标题", "sourceURL": "来源链接"}]
            }

            分类要求：
            - countermeasures 只放治理措施、制度安排、执行路径；
            - standardSentences 只放可直接写进申论的规范表达；
            - examples 只放具体案例、现象、事实；
            - templates 只放可复用结构，如「问题-原因-对策-意义」。
            - 合并重复或高度相似内容，不要编造事实，保留来源标题。
            """,
            user: "分析对象：\(title)\n\n\(source)",
            temperature: 0.2,
            responseFormat: .init(type: "json_object")
        )

        guard let json = Self.extractJSONObject(from: Self.stripCodeFence(content)),
              let data = json.data(using: .utf8),
              let result = try? JSONDecoder().decode(ShenlunMaterialAnalysis.self, from: data) else {
            throw DeepSeekError.decodingFailed("AI 未返回有效的申论素材分类 JSON")
        }
        return result.deduplicated()
    }

    /// 核验搜索候选，判断是否能形成“题干正文 → 首发页面”的闭合来源链。
    func assessSource(stem: String, candidates: [SourceCandidate]) async throws -> SourceAssessment {
        let limitedCandidates = Array(candidates.prefix(5))
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        let candidateData = try encoder.encode(limitedCandidates)
        let candidateJSON = String(data: candidateData, encoding: .utf8) ?? "[]"
        let content = try await freeformChat(
            system: """
            你是文章来源核验员。根据题干正文与搜索候选判断原始发表页。
            只返回 JSON 对象，不要 markdown 或额外解释：
            {
              "confirmed": true,
              "selectedURL": "候选中的完整 URL；不确认则为空",
              "confidence": 0.0,
              "evidence": "正文连续匹配、发布时间、站点及来源链证据",
              "rejectionSummary": "排除转载、题库、聚合页的理由",
              "hasSourceChainGap": false
            }
            只允许从候选 URL 中选择 selectedURL，绝不能创造、改写或补全 URL。
            题库、培训、聚合页面不能作为原始来源；标明转载或引用其他来源的页面不能确认为首发。
            证据不足、发布时间或来源链无法闭合时，confirmed 必须为 false。
            """,
            user: "题干：\n\(stem)\n\n候选（最多 5 条）：\n\(candidateJSON)",
            temperature: 0,
            responseFormat: .init(type: "json_object")
        )

        guard let json = Self.extractJSONObject(from: Self.stripCodeFence(content)),
              let data = json.data(using: .utf8),
              var assessment = try? JSONDecoder().decode(SourceAssessment.self, from: data) else {
            throw DeepSeekError.decodingFailed("AI 未返回有效的来源核验 JSON")
        }

        let allowedURLs = Set(limitedCandidates.map(\.url))
        if assessment.confirmed && !allowedURLs.contains(assessment.selectedURL) {
            assessment.confirmed = false
            assessment.selectedURL = ""
            assessment.hasSourceChainGap = true
            assessment.evidence = "核验结果引用了候选列表之外的网址，已拒绝。"
        }
        return assessment
    }

    /// 用 DeepSeek 视觉模型识别题目图片，直接返回拆分好的题干与选项。
    /// 需要使用多模态模型（如 deepseek-v4-flash / deepseek-v4-pro）；纯文本模型会报错。
    /// - Parameters:
    ///   - imageData: 图片二进制（JPEG/PNG）
    ///   - visionModel: 视觉模型名
    func recognizeQuestion(imageData: Data, visionModel: String) async throws -> VisionOCRResult {
        guard !apiKey.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw DeepSeekError.missingAPIKey
        }
        guard let url = URL(string: baseURL) else {
            throw DeepSeekError.invalidURL
        }

        let dataURI = "data:image/jpeg;base64,\(imageData.base64EncodedString())"
        let systemText = """
        你是一个严谨的 OCR 与排版助手。请准确识别图片中的这道公考行测题目，
        逐字转写，不要改写、不要解题、不要补全缺失内容。
        只返回一个 JSON 对象，不要任何额外文字或 markdown 代码块：
        {
          "stem": "题干完整文字",
          "optionA": "A 选项文字（不含 A 字母前缀）",
          "optionB": "B 选项文字",
          "optionC": "C 选项文字",
          "optionD": "D 选项文字",
          "optionE": "E 选项文字，没有则空字符串",
          "questionSubtype": "若为选词填空填 cloze，否则填 other",
          "rawText": "图片中全部文字的原始转写"
        }
        若某个选项不存在则填空字符串。
        """

        let body = VisionRequest(
            model: visionModel,
            messages: [
                .init(role: "system", content: [.text(systemText)]),
                .init(role: "user", content: [
                    .text("请识别这张行测题目图片。"),
                    .imageURL(dataURI)
                ])
            ],
            temperature: 0.0,
            response_format: .init(type: "json_object")
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw DeepSeekError.emptyResponse
        }
        guard (200...299).contains(http.statusCode) else {
            let bodyText = String(data: data, encoding: .utf8) ?? ""
            // 该模型/接口不支持图片输入：服务端拒绝 image_url 内容块
            if bodyText.contains("image_url") || bodyText.contains("unknown variant") {
                throw DeepSeekError.imageNotSupported(visionModel)
            }
            throw DeepSeekError.httpError(http.statusCode, bodyText)
        }

        let chatResponse = try JSONDecoder().decode(ChatResponse.self, from: data)
        guard let content = chatResponse.choices.first?.message.content,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DeepSeekError.emptyResponse
        }

        guard let json = Self.extractJSONObject(from: Self.stripCodeFence(content)),
              let jsonData = json.data(using: .utf8),
              let result = try? JSONDecoder().decode(VisionOCRResult.self, from: jsonData) else {
            // 解析失败也别浪费识别结果：把原文塞进 rawText / stem 让用户手动整理
            return VisionOCRResult(stem: content, rawText: content)
        }
        return result
    }

    /// 用 DeepSeek 文本模型整理 OCR 文字，拆分成题干与选项。
    /// 适用于 DeepSeek 官方接口（纯文本即可，无需多模态）。
    /// - Parameters:
    ///   - ocrText: 本地 OCR 得到的原始文字
    ///   - model: 文本模型名（如 deepseek-v4-flash）
    func structureQuestion(ocrText: String, model: String) async throws -> VisionOCRResult {
        guard !apiKey.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw DeepSeekError.missingAPIKey
        }
        guard let url = URL(string: baseURL) else {
            throw DeepSeekError.invalidURL
        }

        let systemText = """
        你是文本整理助手。下面给你的是 OCR 从一道公考行测题目图片中识别出的文字，
        可能存在换行错乱、选项与题干粘连、个别错别字。请你整理并拆分，要求：
        - 忠实原文，不要解题、不要新增或编造内容；
        - 可以修正明显的 OCR 错字和多余空格；
        - 去掉选项前的「A. / A、/（A）」等标号，只保留选项正文。
        只返回一个 JSON 对象，不要任何额外文字或 markdown 代码块：
        {
          "stem": "题干完整文字",
          "optionA": "A 选项正文",
          "optionB": "B 选项正文",
          "optionC": "C 选项正文",
          "optionD": "D 选项正文",
          "optionE": "E 选项正文，没有则空字符串",
          "questionSubtype": "若为选词填空填 cloze，否则填 other",
          "rawText": "整理后的完整文字"
        }
        """

        let body = ChatRequest(
            model: model,
            messages: [
                .init(role: "system", content: systemText),
                .init(role: "user", content: ocrText)
            ],
            temperature: 0.0,
            response_format: .init(type: "json_object")
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw DeepSeekError.emptyResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw DeepSeekError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }

        let chatResponse = try JSONDecoder().decode(ChatResponse.self, from: data)
        guard let content = chatResponse.choices.first?.message.content,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DeepSeekError.emptyResponse
        }

        guard let json = Self.extractJSONObject(from: Self.stripCodeFence(content)),
              let jsonData = json.data(using: .utf8),
              let result = try? JSONDecoder().decode(VisionOCRResult.self, from: jsonData) else {
            throw DeepSeekError.decodingFailed("AI 未返回有效的拆分结果")
        }
        return result
    }

    /// 从文本中提取 JSON 并解码。兼容模型偶尔包裹的 ```json 代码块。
    static func parseJSON(from text: String) -> AIAnalysisResult? {
        let cleaned = stripCodeFence(text)
        guard let jsonString = extractJSONObject(from: cleaned),
              let data = jsonString.data(using: .utf8) else {
            return nil
        }
        return try? JSONDecoder().decode(AIAnalysisResult.self, from: data)
    }

    // MARK: - 分析 V2

    /// 构建一次 V2 请求（纯函数，便于测试断言 max_tokens / JSON 格式 / 温度）。
    static func makeAnalysisV2Request(
        input: AnalysisInput,
        mode: AnalysisRequestMode,
        core: AIAnalysisV2? = nil,
        repairContext: AnalysisV2RepairContext? = nil,
        maxTokensOverride: Int? = nil
    ) throws -> DeepSeekAnalysisV2Request {
        let maxTokens: Int
        switch mode {
        case .core:
            maxTokens = 700
        case .details:
            maxTokens = (input.questionType == .shuliang || input.questionType == .ziliao) ? 1_100 : 900
        case .repair:
            maxTokens = maxTokensOverride ?? 700
        }
        return DeepSeekAnalysisV2Request(
            maxTokens: maxTokens,
            temperature: mode == .repair ? 0 : 0.15,
            responseFormat: .init(type: "json_object"),
            systemPrompt: PromptBuilder.analysisV2SystemPrompt(mode: mode),
            userPrompt: PromptBuilder.analysisV2(
                input: input,
                mode: mode,
                core: core,
                repairContext: repairContext
            )
        )
    }

    /// 解码 V2 分析 JSON（兼容代码块包裹与前后杂文）。
    static func decodeAnalysisV2(from content: String) -> AIAnalysisV2? {
        let cleaned = stripCodeFence(content)
        guard let jsonString = extractJSONObject(from: cleaned),
              let data = jsonString.data(using: .utf8) else {
            return nil
        }
        return try? JSONDecoder().decode(AIAnalysisV2.self, from: data)
    }

    /// 生成结构化阶段性复盘报告（V2，替代自由格式 Markdown 方法）。
    func generatePeriodicReportV2(summary: String) async throws -> PeriodicReportV2 {
        let content = try await freeformChat(
            system: PromptBuilder.periodicReportV2System(),
            user: PromptBuilder.periodicReportV2User(summary: summary),
            temperature: 0.2,
            responseFormat: .init(type: "json_object")
        )
        guard let json = Self.extractJSONObject(from: Self.stripCodeFence(content)),
              let data = json.data(using: .utf8),
              let report = try? JSONDecoder().decode(PeriodicReportV2.self, from: data) else {
            throw DeepSeekError.decodingFailed("AI 未返回有效的结构化复盘报告 JSON")
        }
        return report.normalized
    }

    /// 生成结构化练习题（V2，一题一卡，答案隐藏）。
    func generatePracticeQuestionsV2(weaknessSummary: String) async throws -> [PracticeQuestionV2] {
        let content = try await freeformChat(
            system: PromptBuilder.practiceQuestionsV2System(),
            user: PromptBuilder.practiceQuestionsV2User(weaknessSummary: weaknessSummary),
            temperature: 0.5,
            responseFormat: .init(type: "json_object")
        )
        guard let json = Self.extractJSONObject(from: Self.stripCodeFence(content)),
              let data = json.data(using: .utf8),
              let wrapper = try? JSONDecoder().decode(PracticeQuestionSetV2.self, from: data) else {
            throw DeepSeekError.decodingFailed("AI 未返回有效的练习题 JSON")
        }
        var seenIDs = Set<String>()
        let valid = wrapper.questions.filter { question in
            guard !question.stem.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !question.options.isEmpty,
                  question.options.map(Self.optionLetter(of:)).contains(question.correctAnswer) else {
                return false
            }
            return seenIDs.insert(question.id).inserted
        }
        return Array(valid.prefix(5))
    }

    /// 单篇申论分析：一次请求只分析一篇文章（V2）。
    func generateShenlunAnalysis(
        article: OpinionArticle,
        context: ShenlunArticleContext
    ) async throws -> ShenlunArticleAnalysisPayload {
        let content = try await freeformChat(
            system: PromptBuilder.shenlunAnalysisV2System(),
            user: PromptBuilder.shenlunAnalysisV2User(article: article, context: context),
            temperature: 0.2,
            responseFormat: .init(type: "json_object")
        )
        guard let json = Self.extractJSONObject(from: Self.stripCodeFence(content)),
              let data = json.data(using: .utf8),
              let payload = try? JSONDecoder().decode(ShenlunArticleAnalysisPayload.self, from: data) else {
            throw DeepSeekError.decodingFailed("AI 未返回有效的申论分析 JSON")
        }
        return payload
    }

    /// 结构化申论答题辅助反馈（不宣称官方分数）。
    func generateShenlunFeedback(
        taskRequirement: String = "",
        answer: String,
        candidatePoints: [ShenlunCandidatePoint]
    ) async throws -> ShenlunFeedbackV2 {
        let content = try await freeformChat(
            system: PromptBuilder.shenlunFeedbackV2System(),
            user: PromptBuilder.shenlunFeedbackV2User(
                taskRequirement: taskRequirement,
                answer: answer,
                candidatePoints: candidatePoints
            ),
            temperature: 0.2,
            responseFormat: .init(type: "json_object")
        )
        guard let json = Self.extractJSONObject(from: Self.stripCodeFence(content)),
              let data = json.data(using: .utf8),
              let feedback = try? JSONDecoder().decode(ShenlunFeedbackV2.self, from: data) else {
            throw DeepSeekError.decodingFailed("AI 未返回有效的申论反馈 JSON")
        }
        let forbidden = ["官方评分", "官方分数", "阅卷分数"]
        let allText = ([feedback.displayTitle, feedback.summary]
            + feedback.strengths + feedback.weaknesses + feedback.suggestions).joined()
        guard feedback.schemaVersion == 2,
              feedback.disclaimer == "AI 辅助分析，不代表官方阅卷分数",
              !forbidden.contains(where: allText.contains) else {
            throw DeepSeekError.decodingFailed("AI 反馈未通过免责声明校验")
        }
        return feedback
    }

    private static func stripCodeFence(_ text: String) -> String {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("```") {
            t = t.replacingOccurrences(of: "```json", with: "")
            t = t.replacingOccurrences(of: "```", with: "")
        }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 截取第一个 { 到最后一个 } 之间的内容
    private static func extractJSONObject(from text: String) -> String? {
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"),
              start < end else {
            return nil
        }
        return String(text[start...end])
    }

    private static func optionLetter(of option: String) -> String {
        let trimmed = option.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "" }
        return String(first)
    }
}

// MARK: - AnalysisV2Client

extension DeepSeekService: AnalysisV2Client {
    func requestAnalysisV2(input: AnalysisInput, mode: AnalysisRequestMode) async throws -> DeepSeekAnalysisResponse {
        let request = try Self.makeAnalysisV2Request(input: input, mode: mode)
        return try await sendAnalysisV2(request, input: input, mode: mode)
    }

    func requestDetails(input: AnalysisInput, core: AIAnalysisV2) async throws -> DeepSeekAnalysisResponse {
        let request = try Self.makeAnalysisV2Request(input: input, mode: .details, core: core)
        return try await sendAnalysisV2(request, input: input, mode: .details)
    }

    func repairAnalysisV2(
        input: AnalysisInput,
        invalid: String,
        validationErrors: [AnalysisValidationError]
    ) async throws -> DeepSeekAnalysisResponse {
        let request = try Self.makeAnalysisV2Request(
            input: input,
            mode: .repair,
            repairContext: .init(invalidJSON: invalid, validationErrors: validationErrors)
        )
        return try await sendAnalysisV2(request, input: input, mode: .repair)
    }

    private func sendAnalysisV2(
        _ request: DeepSeekAnalysisV2Request,
        input: AnalysisInput,
        mode: AnalysisRequestMode
    ) async throws -> DeepSeekAnalysisResponse {
        guard !apiKey.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw DeepSeekError.missingAPIKey
        }
        guard let url = URL(string: baseURL) else {
            throw DeepSeekError.invalidURL
        }

        let body = ChatRequest(
            model: model,
            messages: [
                .init(role: "system", content: request.systemPrompt),
                .init(role: "user", content: request.userPrompt)
            ],
            temperature: request.temperature,
            response_format: .init(type: request.responseFormat.type),
            max_tokens: request.maxTokens
        )

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.timeoutInterval = 60
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        urlRequest.httpBody = try JSONEncoder().encode(body)

        let start = Date()
        let (data, response) = try await session.data(for: urlRequest)
        let latency = Int(Date().timeIntervalSince(start) * 1_000)

        guard let http = response as? HTTPURLResponse else {
            throw DeepSeekError.emptyResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw DeepSeekError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }

        let chatResponse = try JSONDecoder().decode(ChatResponse.self, from: data)
        guard let content = chatResponse.choices.first?.message.content,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DeepSeekError.emptyResponse
        }

        let metadata = AnalysisRequestMetadata(
            finishReason: chatResponse.choices.first?.finish_reason ?? "",
            promptTokens: chatResponse.usage?.prompt_tokens ?? 0,
            completionTokens: chatResponse.usage?.completion_tokens ?? 0,
            requestID: chatResponse.id ?? "",
            latencyMilliseconds: latency
        )

        // 只记录请求 ID、模式、题型与计数，绝不记录题干、密钥或响应正文。
        logger.debug(
            "analysisV2 finished requestID=\(metadata.requestID, privacy: .public) mode=\(mode.rawValue, privacy: .public) type=\(input.questionType.rawValue, privacy: .public) promptTokens=\(metadata.promptTokens) completionTokens=\(metadata.completionTokens) latencyMs=\(metadata.latencyMilliseconds) finishReason=\(metadata.finishReason, privacy: .public)"
        )

        return DeepSeekAnalysisResponse(content: content, metadata: metadata)
    }
}

// MARK: - 请求/响应 DTO
private extension DeepSeekService {
    struct ChatRequest: Encodable {
        let model: String
        let messages: [Message]
        let temperature: Double
        let response_format: ResponseFormat?
        let max_tokens: Int?

        init(
            model: String,
            messages: [Message],
            temperature: Double,
            response_format: ResponseFormat?,
            max_tokens: Int? = nil
        ) {
            self.model = model
            self.messages = messages
            self.temperature = temperature
            self.response_format = response_format
            self.max_tokens = max_tokens
        }

        struct Message: Encodable {
            let role: String
            let content: String
        }
        struct ResponseFormat: Encodable {
            let type: String
        }
    }

    struct ChatResponse: Decodable {
        let choices: [Choice]
        let usage: Usage?
        let id: String?
        struct Choice: Decodable {
            let message: Message
            let finish_reason: String?
        }
        struct Message: Decodable {
            let content: String?
        }
        struct Usage: Decodable {
            let prompt_tokens: Int?
            let completion_tokens: Int?
        }
    }

    // 多模态请求（content 为数组，支持文本 + 图片）
    struct VisionRequest: Encodable {
        let model: String
        let messages: [Message]
        let temperature: Double
        let response_format: ChatRequest.ResponseFormat?

        struct Message: Encodable {
            let role: String
            let content: [ContentPart]
        }
        enum ContentPart: Encodable {
            case text(String)
            case imageURL(String)

            enum CodingKeys: String, CodingKey { case type, text, image_url }
            struct ImageURL: Encodable { let url: String }

            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                switch self {
                case .text(let t):
                    try c.encode("text", forKey: .type)
                    try c.encode(t, forKey: .text)
                case .imageURL(let url):
                    try c.encode("image_url", forKey: .type)
                    try c.encode(ImageURL(url: url), forKey: .image_url)
                }
            }
        }
    }
}

// MARK: - 分析 V2 请求 DTO

/// 一次 V2 请求的可测试描述（不含密钥与题干原文之外的敏感内容）。
struct DeepSeekAnalysisV2Request: Equatable {
    var maxTokens: Int
    var temperature: Double
    var responseFormat: DeepSeekResponseFormat
    var systemPrompt: String
    var userPrompt: String
}

struct DeepSeekResponseFormat: Equatable {
    var type: String
}

/// DeepSeek 视觉识别返回的结构化结果（题干 + 选项 + 原始转写）。
struct VisionOCRResult: Decodable {
    var stem: String = ""
    var optionA: String = ""
    var optionB: String = ""
    var optionC: String = ""
    var optionD: String = ""
    var optionE: String? = nil
    var questionSubtype: QuestionSubtype?
    var rawText: String = ""

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func str(_ k: CodingKeys) -> String { (try? c.decode(String.self, forKey: k)) ?? "" }
        stem = str(.stem)
        optionA = str(.optionA)
        optionB = str(.optionB)
        optionC = str(.optionC)
        optionD = str(.optionD)
        let e = str(.optionE)
        optionE = e.isEmpty ? nil : e
        questionSubtype = try? c.decodeIfPresent(QuestionSubtype.self, forKey: .questionSubtype)
        rawText = str(.rawText)
    }

    init(stem: String = "", rawText: String = "") {
        self.stem = stem
        self.rawText = rawText
    }

    enum CodingKeys: String, CodingKey {
        case stem, optionA, optionB, optionC, optionD, optionE, questionSubtype, rawText
    }
}
