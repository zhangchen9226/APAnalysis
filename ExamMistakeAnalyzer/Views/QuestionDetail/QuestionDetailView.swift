import SwiftUI
import SwiftData

struct QuestionDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettings

    @Query private var allRecords: [QuestionRecord]
    @Bindable var record: QuestionRecord
    @StateObject private var vm = QuestionDetailViewModel()

    @State private var showEdit = false
    @State private var showDeleteConfirm = false

    private var storage: StorageService { StorageService(context: modelContext) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let data = record.loadImageData(),
                   let img = PlatformImageBridge.image(from: data) {
                    Image(platform: img)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 260)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                questionCard
                answerCard
                if shouldShowSourceTrace { sourceTraceCard }
                if record.hasAIAnalysis { aiCard } else { aiPlaceholder }
                if !similarRecords.isEmpty { similarCard }
                reviewCard

                if let error = vm.errorMessage {
                    Text(error).foregroundStyle(.red).font(.callout)
                }
            }
            .padding()
        }
        .background(Color.platformGroupedBackground)
        .navigationTitle("错题详情")
        .inlineNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { showEdit = true } label: { Label("编辑", systemImage: "pencil") }
                    Button {
                        Task { await vm.reanalyze(record: record, settings: settings, storage: storage) }
                    } label: { Label("重新 AI 分析", systemImage: "sparkles") }
                    if shouldShowSourceTrace {
                        Button {
                            Task { await vm.retrace(record: record, settings: settings, storage: storage) }
                        } label: { Label("重新溯源", systemImage: "magnifyingglass") }
                    }
                    Divider()
                    Button(role: .destructive) { showDeleteConfirm = true } label: {
                        Label("删除", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showEdit) {
            EditQuestionView(record: record)
        }
        .confirmationDialog("确定删除这道错题？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                vm.delete(record: record, storage: storage)
                dismiss()
            }
        }
    }

    private var shouldShowSourceTrace: Bool {
        SourceTraceEngine.isCloze(
            stem: record.questionStem,
            options: record.options.map(\.text),
            aiSubtype: nil
        ) || ![SourceTraceStatus.pending, .notApplicable].contains(record.sourceTraceResult.status)
    }

    private var sourceTraceCard: some View {
        let result = record.sourceTraceResult
        return CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                Label("文章来源溯源", systemImage: "doc.text.magnifyingglass")
                    .font(.headline)
                    .foregroundStyle(.blue)

                sourceTraceSummary(result)

                if !result.evidence.isEmpty {
                    Text(result.evidence)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                if !result.candidates.isEmpty {
                    DisclosureGroup("查看已核验候选（\(result.candidates.count)）") {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(result.candidates) { candidate in
                                candidateRow(candidate)
                                if candidate.id != result.candidates.last?.id { Divider() }
                            }
                        }
                        .padding(.top, 8)
                    }
                }

                Button {
                    Task { await vm.retrace(record: record, settings: settings, storage: storage) }
                } label: {
                    if vm.isTracingSource {
                        HStack { ProgressView(); Text("正在重新溯源…") }
                    } else {
                        Label("重新溯源", systemImage: "arrow.clockwise")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(vm.isTracingSource)
            }
        }
    }

    @ViewBuilder
    private func sourceTraceSummary(_ result: SourceTraceResult) -> some View {
        switch result.status {
        case .confirmed:
            Label("已确认原始发表页 · 置信度 \(Int(result.confidence * 100))%", systemImage: "checkmark.seal.fill")
                .foregroundStyle(.green)
            if let url = URL(string: result.sourceURL) {
                Link(destination: url) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(result.sourceTitle).font(.subheadline.weight(.semibold))
                        Text([result.sourceSiteName, result.sourcePublishedAtText]
                            .filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption)
                    }
                }
            }
        case .unconfirmed:
            Label("证据不足，暂不确认原文", systemImage: "questionmark.circle")
                .foregroundStyle(.orange)
        case .missingConfiguration:
            Label("未配置百度搜索 API Key", systemImage: "key")
                .foregroundStyle(.orange)
        case .failed:
            Label("上次溯源失败，可重新尝试", systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange)
        case .tracing:
            HStack { ProgressView(); Text("正在核验来源…") }
        case .pending:
            Text("尚未进行文章来源溯源").foregroundStyle(.secondary)
        case .notApplicable:
            EmptyView()
        }
    }

    private func candidateRow(_ candidate: SourceCandidate) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let url = URL(string: candidate.url) {
                Link(candidate.title, destination: url)
                    .font(.callout.weight(.semibold))
            } else {
                Text(candidate.title).font(.callout.weight(.semibold))
            }
            Text([candidate.siteName, candidate.publishedAtText]
                .filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(.secondary)
            if !candidate.exclusionReason.isEmpty {
                Label(candidate.exclusionReason, systemImage: "xmark.circle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 题目卡片
    private var questionCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    TypeBadge(type: record.typeEnum)
                    StatusBadge(status: record.masteryEnum)
                    Spacer()
                    Text("难度 \(record.difficulty)★").font(.caption).foregroundStyle(.secondary)
                }
                Text(record.questionStem.isEmpty ? record.ocrRawText : record.questionStem)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)

                ForEach(record.options, id: \.label) { option in
                    HStack(alignment: .top, spacing: 8) {
                        Text(option.label)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(optionColor(option.label))
                            .frame(width: 20, alignment: .leading)
                        Text(option.text).font(.callout)
                    }
                }

                if !record.tags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack { ForEach(record.tags, id: \.self) { TagChip(text: $0) } }
                    }
                }
            }
        }
    }

    private func optionColor(_ label: String) -> Color {
        if label == record.correctAnswer.uppercased() { return .green }
        if label == record.userAnswer.uppercased() { return .red }
        return .primary
    }

    // MARK: - 作答卡片
    private var answerCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 24) {
                    AnswerBadge(label: "正确答案", value: record.correctAnswer, isCorrect: true)
                    AnswerBadge(label: "我的答案", value: record.userAnswer, isCorrect: false)
                }
                if !record.userReason.isEmpty {
                    InfoBlock(title: "我的选择理由", systemImage: "text.bubble", content: record.userReason, tint: .secondary)
                }
            }
        }
    }

    // MARK: - AI 分析卡片
    private var aiCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 16) {
                Label("AI 分析", systemImage: "sparkles")
                    .font(.headline).foregroundStyle(.purple)

                // 若有结构化结果分块展示；否则展示原始文本
                if hasStructured {
                    InfoBlock(title: "错误类型", systemImage: "exclamationmark.triangle", content: record.errorType, tint: .red)
                    InfoBlock(title: "思维漏洞", systemImage: "brain.head.profile", content: record.thinkingBug, tint: .orange)
                    InfoBlock(title: "涉及知识点", systemImage: "book", content: record.knowledgePoint, tint: .blue)
                    if !record.solutionWalkthrough.isEmpty {
                        InfoBlock(title: "正确解题步骤", systemImage: "list.number", content: record.solutionWalkthrough, tint: .cyan)
                    }
                    if !record.optionAnalysis.isEmpty {
                        InfoBlock(title: "逐选项分析", systemImage: "checklist", content: record.optionAnalysis, tint: .purple)
                    }
                    InfoBlock(title: "正确答案为什么对", systemImage: "checkmark.circle", content: record.whyCorrectAnswerIsRight, tint: .green)
                    InfoBlock(title: "我的答案为什么错", systemImage: "xmark.circle", content: record.whyUserAnswerIsWrong, tint: .red)
                    InfoBlock(title: "改进建议", systemImage: "lightbulb", content: record.improvementSuggestion, tint: .teal)
                    InfoBlock(title: "类似陷阱提醒", systemImage: "exclamationmark.shield", content: record.similarTrap, tint: .pink)
                    if !record.examTip.isEmpty {
                        InfoBlock(title: "应试技巧", systemImage: "bolt.fill", content: record.examTip, tint: .yellow)
                    }
                    InfoBlock(title: "后续训练建议", systemImage: "figure.run", content: record.nextPracticeAdvice, tint: .indigo)
                } else {
                    Text(record.aiAnalysis)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if vm.isAnalyzing { ProgressView("分析中…") }
            }
        }
    }

    private var hasStructured: Bool {
        !record.thinkingBug.isEmpty || !record.knowledgePoint.isEmpty
            || !record.whyUserAnswerIsWrong.isEmpty || !record.errorType.isEmpty
    }

    // MARK: - 相似错题
    // ponytail: O(n) scan over all records, fine for <1000 错题; index if it matters
    private var similarRecords: [QuestionRecord] {
        let kp = record.knowledgePoint.trimmingCharacters(in: .whitespacesAndNewlines)
        let et = record.errorType.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !kp.isEmpty || !et.isEmpty else { return [] }
        return allRecords.filter { r in
            r.id != record.id && (
                (!kp.isEmpty && r.knowledgePoint.contains(kp)) ||
                (!et.isEmpty && !r.errorType.isEmpty && r.errorType == et)
            )
        }.prefix(5).map { $0 } // ponytail: cap at 5, show more via list if needed
    }

    private var similarCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                Label("相似错题 (\(similarRecords.count))", systemImage: "link")
                    .font(.headline).foregroundStyle(.orange)
                Text("你在相同知识点或相同错误类型上犯过类似的错")
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(similarRecords, id: \.id) { r in
                    NavigationLink {
                        QuestionDetailView(record: r)
                    } label: {
                        HStack(spacing: 8) {
                            TypeBadge(type: r.typeEnum)
                            Text(r.stemSummary)
                                .font(.callout).lineLimit(2)
                                .foregroundStyle(.primary)
                            Spacer()
                            if !r.errorType.isEmpty {
                                Text(r.errorType)
                                    .font(.caption2)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Color.red.opacity(0.12))
                                    .foregroundStyle(.red)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }
            }
        }
    }

    private var aiPlaceholder: some View {
        CardContainer {
            VStack(spacing: 12) {
                Text("还没有 AI 分析").font(.subheadline).foregroundStyle(.secondary)
                Button {
                    Task { await vm.reanalyze(record: record, settings: settings, storage: storage) }
                } label: {
                    if vm.isAnalyzing {
                        HStack { ProgressView(); Text("分析中…") }
                    } else {
                        Label("开始 AI 分析", systemImage: "sparkles")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(vm.isAnalyzing)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - 复盘卡片
    private var reviewCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                Text("复盘").font(.headline)
                HStack {
                    Label("\(record.reviewCount) 次", systemImage: "arrow.triangle.2.circlepath")
                        .font(.callout)
                    Spacer()
                    if let last = record.lastReviewedAt {
                        Text("上次：\(last.shortDateTime)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let next = record.nextReviewAt {
                    Text("下次复盘：\(next.shortDate)").font(.caption).foregroundStyle(.secondary)
                }

                Divider()
                Text("掌握状态").font(.subheadline.weight(.semibold))
                HStack(spacing: 10) {
                    ForEach(MasteryStatus.allCases) { status in
                        Button {
                            vm.setMastery(status, record: record, storage: storage)
                        } label: {
                            Text(status.rawValue)
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(record.masteryEnum == status ? status.color : Color.platformTertiaryFill)
                                .foregroundStyle(record.masteryEnum == status ? .white : .primary)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}
