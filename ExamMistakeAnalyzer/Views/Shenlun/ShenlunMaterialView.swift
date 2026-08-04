import SwiftUI
import SwiftData

@MainActor
private final class ShenlunMaterialModel: ObservableObject {
    @Published var articles = OpinionArticleStore.load()
    @Published var query = ""
    @Published var analysis = ShenlunMaterialCache.loadAnalysis()
    @Published var analyzedURLs = ShenlunMaterialCache.loadAnalyzedURLs()
    @Published var isLoading = false
    @Published var errorMessage: String?

    var filtered: [OpinionArticle] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return articles }
        return articles.filter { $0.title.localizedCaseInsensitiveContains(q) || $0.content.localizedCaseInsensitiveContains(q) }
    }

    var pendingFiltered: [OpinionArticle] {
        filtered.filter { !analyzedURLs.contains($0.url) }
    }

    func analyzeLatest(settings: AppSettings) async {
        await analyze(Array(pendingFiltered.prefix(20)), title: "未分析的人民锐评", settings: settings)
    }

    func analyze(_ article: OpinionArticle, settings: AppSettings) async {
        if analyzedURLs.contains(article.url) {
            errorMessage = "这篇文章已经分析过，已跳过重复请求。"
            return
        }
        await analyze([article], title: article.title, settings: settings)
    }

    func analyzeLatestV2(settings: AppSettings, context: ModelContext) async {
        let repository = ShenlunMaterialRepository(context: context)
        let succeededURLs: Set<String>
        do {
            succeededURLs = Set(try repository.articleRecords().filter {
                $0.stateRaw == ShenlunArticleState.succeeded.rawValue
            }.map(\.articleURL))
        } catch {
            errorMessage = "申论分析状态读取失败：\(error.localizedDescription)"
            return
        }
        let pending = filtered.filter { !succeededURLs.contains($0.url) }
        guard !pending.isEmpty else {
            errorMessage = "当前筛选结果没有待分析文章。"
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        for article in pending.prefix(5) {
            do {
                try await analyzeV2Article(article, settings: settings, repository: repository)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func analyzeV2(_ article: OpinionArticle, settings: AppSettings, context: ModelContext) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await analyzeV2Article(
                article,
                settings: settings,
                repository: ShenlunMaterialRepository(context: context)
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func analyzeV2Article(
        _ article: OpinionArticle,
        settings: AppSettings,
        repository: ShenlunMaterialRepository
    ) async throws {
        guard settings.hasAPIKey else { throw DeepSeekError.missingAPIKey }
        let service = settings.makeDeepSeekService()
        let pipeline = ShenlunAnalysisPipeline { article, context in
            try await service.generateShenlunAnalysis(article: article, context: context)
        }
        let outcome = await pipeline.analyze(article)
        try repository.apply(outcome: outcome, article: article)
        if outcome.acceptedCount == 0 {
            throw DeepSeekError.decodingFailed("本次输出没有通过原文与字段校验，已保留上次有效素材。")
        }
    }

    private func analyze(_ source: [OpinionArticle], title: String, settings: AppSettings) async {
        guard settings.hasAPIKey else {
            errorMessage = "请先在设置页填写 DeepSeek API Key。"
            return
        }
        guard !source.isEmpty else {
            errorMessage = "当前文章都已分析过，没有新的内容需要请求 DeepSeek。"
            return
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let result = try await settings.makeDeepSeekService().generateShenlunMaterials(title: title, articles: source)
            analysis = analysis.merged(with: result)
            analyzedURLs.formUnion(source.map(\.url))
            ShenlunMaterialCache.saveAnalysis(analysis)
            ShenlunMaterialCache.saveAnalyzedURLs(analyzedURLs)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ShenlunMaterialView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var composition: AppComposition
    @Environment(\.modelContext) private var modelContext
    @StateObject private var model = ShenlunMaterialModel()
    @Query private var articleRecords: [ShenlunArticleAnalysisRecord]
    @State private var didAttemptMigration = false

    var body: some View {
        List {
                if composition.flags.shenlunV2 {
                    Section("申论素材库（V2）") {
                        NavigationLink {
                            ShenlunMaterialLibraryView()
                        } label: {
                            Label("素材库（V2）", systemImage: "square.grid.2x2")
                        }
                        articleStateSummary
                    }
                }

                Section {
                    Button {
                        Task {
                            if composition.flags.shenlunV2 {
                                await model.analyzeLatestV2(settings: settings, context: modelContext)
                            } else {
                                await model.analyzeLatest(settings: settings)
                            }
                        }
                    } label: {
                        Label("分析未处理文章", systemImage: "sparkles")
                    }
                    .disabled(model.isLoading || !hasPendingArticles)

                    if model.isLoading {
                        HStack {
                            ProgressView()
                            Text("DeepSeek 正在整理素材…")
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let error = model.errorMessage {
                        Text(error)
                            .font(.callout)
                            .foregroundStyle(.red)
                    }

                    if !model.analysis.isEmpty {
                        NavigationLink {
                            ShenlunAnalysisView(model: model)
                        } label: {
                            Label("查看分类素材库", systemImage: "square.grid.2x2")
                        }
                    }
                } footer: {
                    Text(footerSummary)
                }

                Section("文章列表") {
                    if model.filtered.isEmpty {
                        EmptyStateView(systemImage: "newspaper", title: "暂无文章", subtitle: "请检查内置数据文件是否打包进 App。")
                    } else {
                        ForEach(model.filtered) { article in
                            NavigationLink(value: article) {
                                HStack(alignment: .top, spacing: 10) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(article.title)
                                            .font(.headline)
                                            .lineLimit(2)
                                        HStack(spacing: 8) {
                                            Text(article.date)
                                            Text("\(article.paragraphs.count) 段")
                                        }
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if isAnalyzed(article) {
                                        Label("已分析", systemImage: "checkmark.circle.fill")
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.green)
                                            .labelStyle(.titleAndIcon)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                }
            }
            .platformGroupedListStyle()
            .searchable(text: $model.query, prompt: "搜索标题或正文")
            .navigationTitle("申论素材")
            .navigationDestination(for: OpinionArticle.self) { article in
                ShenlunArticleDetailView(article: article, model: model)
                    .environmentObject(settings)
                    .environmentObject(composition)
            }
            .onAppear {
                guard composition.flags.shenlunV2, !didAttemptMigration else { return }
                didAttemptMigration = true
                do {
                    _ = try ShenlunLegacyMigrationService(context: modelContext).migrateIfNeeded()
                } catch {
                    model.errorMessage = "旧申论数据迁移失败：\(error.localizedDescription)"
                }
            }
    }

    private var succeededV2URLs: Set<String> {
        Set(articleRecords.filter {
            $0.stateRaw == ShenlunArticleState.succeeded.rawValue
        }.map(\.articleURL))
    }

    private var hasPendingArticles: Bool {
        if composition.flags.shenlunV2 {
            return model.filtered.contains { !succeededV2URLs.contains($0.url) }
        }
        return !model.pendingFiltered.isEmpty
    }

    private var footerSummary: String {
        if composition.flags.shenlunV2 {
            return "内置人民锐评 \(model.articles.count) 篇，V2 已完整分析 \(succeededV2URLs.count) 篇。每次处理当前筛选结果里待分析的前 5 篇。"
        }
        return "内置人民锐评 \(model.articles.count) 篇，已分析 \(model.analyzedURLs.count) 篇。每次处理当前筛选结果里未分析的前 20 篇。"
    }

    private func isAnalyzed(_ article: OpinionArticle) -> Bool {
        composition.flags.shenlunV2
            ? succeededV2URLs.contains(article.url)
            : model.analyzedURLs.contains(article.url)
    }

    private var articleStateSummary: some View {
        let byState = Dictionary(grouping: articleRecords, by: \.stateRaw)
        return HStack(spacing: 10) {
            Text("文章 \(articleRecords.count) 篇")
            ForEach(ShenlunArticleState.allCases, id: \.rawValue) { state in
                if let count = byState[state.rawValue]?.count, count > 0 {
                    Text("\(state.rawValue) \(count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .font(.callout)
    }
}

private struct ShenlunArticleDetailView: View {
    let article: OpinionArticle
    @ObservedObject var model: ShenlunMaterialModel
    var highlightedItem: ShenlunMaterialItem?
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var composition: AppComposition
    @Environment(\.modelContext) private var modelContext
    @Environment(\.appTheme) private var theme
    @Query private var studyEvents: [StudyEventRecord]
    @State private var readingSaved = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(article.title)
                        .font(.title2.weight(.bold))
                    Text(article.date)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                if let highlightedItem {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("引用素材", systemImage: "quote.opening")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.orange)
                        Text(highlightedItem.text)
                            .font(.body.weight(.medium))
                            .textSelection(.enabled)
                        if !highlightedItem.usage.isEmpty {
                            Text(highlightedItem.usage)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.16))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                Button {
                    Task {
                        if composition.flags.shenlunV2 {
                            await model.analyzeV2(article, settings: settings, context: modelContext)
                        } else {
                            await model.analyze(article, settings: settings)
                        }
                    }
                } label: {
                    Label(
                        composition.flags.shenlunV2
                            ? "分析本文申论用法（V2）"
                            : (model.analyzedURLs.contains(article.url) ? "已分析，跳过重复请求" : "分析本文申论用法"),
                        systemImage: "sparkles"
                    )
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(
                    model.isLoading
                        || (!composition.flags.shenlunV2 && model.analyzedURLs.contains(article.url))
                )

                Button {
                    saveReadingEvent()
                } label: {
                    Label(
                        readingCompletedToday ? "今日阅读已记录" : "标记为今日已读",
                        systemImage: readingCompletedToday ? "checkmark.circle.fill" : "bookmark"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(readingCompletedToday)

                if model.isLoading {
                    HStack {
                        ProgressView()
                        Text("DeepSeek 正在分析本文…")
                            .foregroundStyle(.secondary)
                    }
                }

                if let error = model.errorMessage {
                    Text(error)
                        .font(.callout)
                        .foregroundStyle(.red)
                }

                if !model.analysis.isEmpty {
                    NavigationLink {
                        ShenlunAnalysisView(model: model)
                    } label: {
                        Label("查看分类素材库", systemImage: "square.grid.2x2")
                    }
                    .buttonStyle(.bordered)
                }

                ForEach(article.paragraphs, id: \.self) { paragraph in
                    highlightedParagraph(paragraph)
                        .font(.body)
                        .lineSpacing(6)
                        .textSelection(.enabled)
                }
            }
            .padding()
        }
        .background(theme.background)
        .navigationTitle("详情")
        .inlineNavigationTitle()
    }

    private func highlightedParagraph(_ paragraph: String) -> Text {
        guard let quote = highlightedItem?.text.trimmingCharacters(in: .whitespacesAndNewlines),
              !quote.isEmpty else {
            return Text(paragraph)
        }

        var attributed = AttributedString(paragraph)
        if let range = attributed.range(of: quote) {
            attributed[range].backgroundColor = .yellow.opacity(0.45)
        }
        return Text(attributed)
    }

    private func saveReadingEvent() {
        do {
            let now = Date()
            try StudyEventStore(context: modelContext).record(StudyEventRecord(
                kind: .reading,
                occurredAt: now,
                module: "shenlun",
                sourceID: article.url,
                planTaskKey: "\(DailyPlanBuilder.dateKey(for: now, calendar: .beijingFixture))-shenlun-read",
                attemptedCount: 1,
                correctCount: 1,
                outcome: "completed"
            ))
            readingSaved = true
            model.errorMessage = nil
        } catch {
            model.errorMessage = "阅读进度保存失败：\(error.localizedDescription)"
        }
    }

    private var readingCompletedToday: Bool {
        if readingSaved { return true }
        let key = "\(DailyPlanBuilder.dateKey(for: .now, calendar: .beijingFixture))-shenlun-read"
        return studyEvents.contains { $0.planTaskKey == key && $0.sourceID == article.url }
    }
}

private struct ShenlunAnalysisView: View {
    @ObservedObject var model: ShenlunMaterialModel
    @State private var category: MaterialCategory = .countermeasures

    var body: some View {
        VStack(spacing: 0) {
            Picker("分类", selection: $category) {
                ForEach(MaterialCategory.allCases) { category in
                    Text(category.title).tag(category)
                }
            }
            .pickerStyle(.segmented)
            .padding()

            List {
                MaterialCategorySection(
                    category: category,
                    items: category.items(in: model.analysis),
                    articles: model.articles,
                    model: model
                )
            }
            .platformGroupedListStyle()
        }
        .navigationTitle("分类素材库")
        .inlineNavigationTitle()
    }
}

private enum MaterialCategory: CaseIterable, Identifiable {
    case countermeasures
    case standardSentences
    case examples
    case templates

    var id: Self { self }

    var title: String {
        switch self {
        case .countermeasures: "对策"
        case .standardSentences: "规范句子"
        case .examples: "可利用例子"
        case .templates: "模板化内容"
        }
    }

    var systemImage: String {
        switch self {
        case .countermeasures: "checklist"
        case .standardSentences: "text.quote"
        case .examples: "doc.plaintext"
        case .templates: "square.grid.2x2"
        }
    }

    var tint: Color {
        switch self {
        case .countermeasures: .blue
        case .standardSentences: .purple
        case .examples: .orange
        case .templates: .teal
        }
    }

    func items(in analysis: ShenlunMaterialAnalysis) -> [ShenlunMaterialItem] {
        switch self {
        case .countermeasures: analysis.countermeasures
        case .standardSentences: analysis.standardSentences
        case .examples: analysis.examples
        case .templates: analysis.templates
        }
    }
}

private struct MaterialCategorySection: View {
    let category: MaterialCategory
    let items: [ShenlunMaterialItem]
    let articles: [OpinionArticle]
    @ObservedObject var model: ShenlunMaterialModel

    var body: some View {
        Section {
            if items.isEmpty {
                Text("暂无")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(item.text)
                            .font(.body)
                            .textSelection(.enabled)
                        if !item.usage.isEmpty {
                            Text(item.usage)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                        if !item.sourceTitle.isEmpty {
                            if let article = sourceArticle(for: item) {
                                NavigationLink {
                                    ShenlunArticleDetailView(article: article, model: model, highlightedItem: item)
                                } label: {
                                    Label(item.sourceTitle, systemImage: "arrow.turn.down.right")
                                        .font(.caption)
                                        .foregroundStyle(category.tint)
                                }
                            } else {
                                Text(item.sourceTitle)
                                    .font(.caption)
                                    .foregroundStyle(category.tint)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        } header: {
            Label("\(category.title)（\(items.count)）", systemImage: category.systemImage)
                .foregroundStyle(category.tint)
        }
    }

    private func sourceArticle(for item: ShenlunMaterialItem) -> OpinionArticle? {
        articles.first { article in
            (!item.sourceURL.isEmpty && article.url == item.sourceURL) || article.title == item.sourceTitle
        }
    }
}

#Preview {
    ShenlunMaterialView()
        .environmentObject(AppSettings())
        .environmentObject(AppComposition(flags: FeatureFlags(shenlunV2: true)))
}
