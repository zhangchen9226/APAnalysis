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
    @Environment(\.modelContext) private var modelContext
    @StateObject private var model = ShenlunMaterialModel()
    @Query private var articleRecords: [ShenlunArticleAnalysisRecord]

    var body: some View {
        List {
                Section("申论素材库（V2）") {
                    NavigationLink {
                        ShenlunMaterialLibraryView()
                    } label: {
                        Label("素材库（V2）", systemImage: "square.grid.2x2")
                    }
                    articleStateSummary
                }

                Section {
                    Button {
                        Task { await model.analyzeLatest(settings: settings) }
                    } label: {
                        Label("分析未处理文章", systemImage: "sparkles")
                    }
                    .disabled(model.isLoading || model.pendingFiltered.isEmpty)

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
                    Text("内置人民锐评 \(model.articles.count) 篇，已分析 \(model.analyzedURLs.count) 篇。每次只分析当前筛选结果里未处理的前 20 篇。")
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
                                    if model.analyzedURLs.contains(article.url) {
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
            }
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
                    Task { await model.analyze(article, settings: settings) }
                } label: {
                    Label(model.analyzedURLs.contains(article.url) ? "已分析，跳过重复请求" : "分析本文申论用法", systemImage: "sparkles")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.isLoading || model.analyzedURLs.contains(article.url))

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
        .background(Color.platformGroupedBackground)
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
}
