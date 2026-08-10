import SwiftUI
import SwiftData

struct QuestionDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var composition: AppComposition
    @Environment(\.appTheme) private var theme

    @Query private var allRecords: [QuestionRecord]
    @Bindable var record: QuestionRecord
    @StateObject private var vm = QuestionDetailViewModel()

    @State private var showEdit = false
    @State private var showDeleteConfirm = false
    @State private var didConfigure = false
    /// V1 分析详情默认收起，首屏只看错因核心。
    @State private var expandV1Solution = false
    @State private var expandV1Options = false
    @State private var expandV1Advice = false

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
                if composition.flags.sourceTraceV2, let artifact = record.sourceTraceV2Artifact {
                    sourceTraceV2Card(artifact)
                } else if shouldShowSourceTrace {
                    sourceTraceCard
                }
                if record.hasAIAnalysis { aiCard } else { aiPlaceholder }
                if !similarRecords.isEmpty { similarCard }
                reviewCard

                if let error = vm.errorMessage {
                    Text(error).foregroundStyle(.red).font(.callout)
                }
            }
            .padding()
        }
        .background(theme.background)
        .navigationTitle("错题详情")
        .inlineNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { showEdit = true } label: { Label("编辑", systemImage: "pencil") }
                    Button {
                        Task { await vm.reanalyze(record: record, storage: storage, settings: settings) }
                    } label: { Label("重新 AI 分析", systemImage: "sparkles") }
                    if shouldShowSourceTrace {
                        Button {
                            Task { await vm.retrace(record: record, settings: settings, storage: storage) }
                        } label: { Label(sourceTraceActionTitle, systemImage: "magnifyingglass") }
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
        .onAppear {
            guard !didConfigure else { return }
            didConfigure = true
            vm.configure(from: composition)
            vm.hydrateFromRecord(record)
        }
    }

    private var shouldShowSourceTrace: Bool {
        vm.shouldOfferSourceTrace(for: record)
    }

    private var sourceTraceActionTitle: String {
        [SourceTraceStatus.pending, .notApplicable].contains(record.sourceTraceResult.status)
            ? "开始溯源"
            : "重新溯源"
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
                        HStack { ProgressView(); Text("正在溯源…") }
                    } else {
                        Label(sourceTraceActionTitle, systemImage: "arrow.clockwise")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(vm.isTracingSource)
            }
        }
    }

    private func sourceTraceV2Card(_ artifact: SourceTraceArtifactV2) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                Label("文章来源溯源 V2", systemImage: "doc.text.magnifyingglass")
                    .font(.headline)
                    .foregroundStyle(.blue)

                resolutionLabel(artifact.decision.resolution)

                if let id = artifact.decision.selectedCandidateID,
                   let candidate = artifact.candidates.first(where: { $0.id == id }) {
                    candidateSummary(candidate)
                }

                if artifact.candidates.count > 1 {
                    DisclosureGroup("其他候选与排除原因（显示前 10 / 共 \(artifact.candidates.count)）") {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(artifact.candidates.prefix(10))) { candidate in
                                Text(candidate.title)
                                    .font(.callout.weight(.medium))
                                Text(candidate.url)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text("抓取状态：\(candidate.fetchStatus.rawValue)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                if let reason = candidate.exclusionReason, !reason.isEmpty {
                                    Label(reason, systemImage: "xmark.circle")
                                        .font(.caption2)
                                        .foregroundStyle(.orange)
                                }
                            }
                        }
                        .padding(.top, 6)
                    }
                }

                if vm.sourceTraceV2State == .tracing {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("正在核验来源…")
                    }
                }
                if composition.flags.sourceTraceV2 {
                    Button {
                        Task { await vm.traceV2(record: record, settings: settings, storage: storage) }
                    } label: {
                        Label("重新核验来源", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    @ViewBuilder
    private func resolutionLabel(_ resolution: SourceTraceResolution) -> some View {
        switch resolution {
        case .verifiedSource:
            Label("已核验最可信来源页", systemImage: "checkmark.seal.fill")
                .foregroundStyle(.green)
        case .probableSource:
            Label("较可能来源（仍缺闭链证据）", systemImage: "questionmark.circle")
                .foregroundStyle(.orange)
        case .unresolved:
            Label("候选存在但证据未闭合", systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange)
        case .notFound:
            Label("未检索到非题库候选", systemImage: "magnifyingglass")
                .foregroundStyle(.secondary)
        case .accessRestricted:
            Label("找到候选但正文受访问策略限制", systemImage: "lock")
                .foregroundStyle(.orange)
        }
    }

    private func candidateSummary(_ candidate: CandidatePageEvidence) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            let displayURL = candidate.finalURL ?? candidate.url
            if let url = URL(string: displayURL), isHTTP(url) {
                Link(candidate.title, destination: url)
                    .font(.callout.weight(.semibold))
            } else {
                Text(candidate.title)
                    .font(.callout.weight(.semibold))
            }
            Text([candidate.siteName, candidate.publishedDateText ?? ""]
                .filter { !$0.isEmpty }
                .joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("正文覆盖率 \(Int(candidate.bodyCoverage * 100))%")
                .font(.caption)
                .foregroundStyle(.secondary)
            if let excerpt = candidate.evidence.first?.excerpt, !excerpt.isEmpty {
                Text(excerpt)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }

    private func isHTTP(_ url: URL) -> Bool {
        let scheme = url.scheme?.lowercased()
        return scheme == "http" || scheme == "https"
    }

    @ViewBuilder
    private func sourceTraceSummary(_ result: SourceTraceResult) -> some View {
        switch result.status {
        case .confirmed:
            Label("旧版摘要判定，建议重新核验", systemImage: "exclamationmark.shield")
                .foregroundStyle(.orange)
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
        case .pending, .notApplicable:
            Text("尚未进行文章来源溯源").foregroundStyle(.secondary)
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

                if composition.analysisMode == .v2, let v2 = record.analysisV2 {
                    v2AnalysisCard(v2)
                } else if hasStructured {
                    v1AnalysisCard
                } else {
                    Text(record.aiAnalysis)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if vm.analysisState == .loadingCore {
                    HStack(spacing: 8) { ProgressView(); Text("生成核心分析…") }
                } else if vm.analysisState == .loadingDetails {
                    HStack(spacing: 8) { ProgressView(); Text("生成完整解析…") }
                }

                if vm.analysisState == .degraded {
                    HStack(spacing: 12) {
                        Label(vm.errorMessage ?? "分析未通过校验", systemImage: "exclamationmark.triangle")
                            .font(.callout)
                            .foregroundStyle(.orange)
                        Spacer()
                        Button("重试") {
                            Task {
                                await vm.reanalyze(record: record, storage: storage, settings: settings)
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
    }

    /// V1：首屏只放错因核心，步骤/选项/建议默认折叠。
    private var v1AnalysisCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !record.errorType.isEmpty {
                Text(record.errorType)
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Color.red.opacity(0.12))
                    .foregroundStyle(Color.red)
                    .clipShape(Capsule())
            }

            if !record.thinkingBug.isEmpty {
                Text(record.thinkingBug)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !record.whyUserAnswerIsWrong.isEmpty {
                InfoBlock(
                    title: "我为什么错",
                    systemImage: "xmark.circle",
                    content: record.whyUserAnswerIsWrong,
                    tint: .red
                )
            }

            if !record.whyCorrectAnswerIsRight.isEmpty {
                InfoBlock(
                    title: "正确项依据",
                    systemImage: "checkmark.circle",
                    content: record.whyCorrectAnswerIsRight,
                    tint: .green
                )
            }

            if !record.knowledgePoint.isEmpty {
                Label(record.knowledgePoint, systemImage: "book")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if !record.solutionWalkthrough.isEmpty {
                ExpandableAnalysisSection(
                    title: "解题步骤",
                    systemImage: "list.number",
                    identifier: "analysis.v1.solution",
                    isExpanded: $expandV1Solution
                ) {
                    Text(record.solutionWalkthrough)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !record.optionAnalysis.isEmpty {
                ExpandableAnalysisSection(
                    title: "选项点评",
                    systemImage: "checklist",
                    identifier: "analysis.v1.options",
                    isExpanded: $expandV1Options
                ) {
                    Text(record.optionAnalysis)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            let hasAdvice = !record.improvementSuggestion.isEmpty
                || !record.similarTrap.isEmpty
                || !record.examTip.isEmpty
                || !record.nextPracticeAdvice.isEmpty
            if hasAdvice {
                ExpandableAnalysisSection(
                    title: "习惯与训练",
                    systemImage: "lightbulb",
                    identifier: "analysis.v1.advice",
                    isExpanded: $expandV1Advice
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        if !record.improvementSuggestion.isEmpty {
                            InfoBlock(
                                title: "改进建议",
                                systemImage: "arrow.triangle.2.circlepath",
                                content: record.improvementSuggestion,
                                tint: .teal
                            )
                        }
                        if !record.similarTrap.isEmpty {
                            InfoBlock(
                                title: "陷阱提醒",
                                systemImage: "exclamationmark.shield",
                                content: record.similarTrap,
                                tint: .pink
                            )
                        }
                        if !record.examTip.isEmpty {
                            InfoBlock(
                                title: "考场提示",
                                systemImage: "bolt.fill",
                                content: record.examTip,
                                tint: .orange
                            )
                        }
                        if !record.nextPracticeAdvice.isEmpty {
                            InfoBlock(
                                title: "练什么",
                                systemImage: "figure.run",
                                content: record.nextPracticeAdvice,
                                tint: .indigo
                            )
                        }
                    }
                }
            }
        }
    }

    private func v2AnalysisCard(_ analysis: AIAnalysisV2) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            AnalysisSummaryCard(analysis: analysis)

            ExpandableAnalysisSection(
                title: "解题步骤",
                systemImage: "list.number",
                identifier: "analysis.expand.solution",
                isExpanded: Binding(
                    get: { vm.isExpanded(.solution) },
                    set: { _ in vm.toggle(.solution, record: record, storage: storage, settings: settings) }
                )
            ) {
                VStack(alignment: .leading, spacing: 8) {
                    if !analysis.solution.key.isEmpty {
                        Text(analysis.solution.key)
                            .font(.callout.weight(.medium))
                    }
                    ForEach(analysis.solution.steps.indices, id: \.self) { index in
                        Label(analysis.solution.steps[index], systemImage: "arrow.right")
                            .font(.callout)
                    }
                }
            }

            ExpandableAnalysisSection(
                title: "选项分析",
                systemImage: "checklist",
                identifier: "analysis.expand.options",
                isExpanded: Binding(
                    get: { vm.isExpanded(.otherOptions) },
                    set: { _ in vm.toggle(.otherOptions, record: record, storage: storage, settings: settings) }
                )
            ) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(analysis.optionNotes, id: \.option) { note in
                        Label(
                            "\(note.option)：\(note.reason)",
                            systemImage: note.verdict == .correct ? "checkmark.circle.fill" : "xmark.circle.fill"
                        )
                        .font(.callout)
                        .foregroundStyle(note.verdict == .correct ? Color.green : Color.red)
                    }
                }
            }

            ExpandableAnalysisSection(
                title: "知识点与陷阱",
                systemImage: "lightbulb",
                identifier: "analysis.expand.knowledge",
                isExpanded: Binding(
                    get: { vm.isExpanded(.knowledge) },
                    set: { _ in vm.toggle(.knowledge, record: record, storage: storage, settings: settings) }
                )
            ) {
                VStack(alignment: .leading, spacing: 8) {
                    if !analysis.knowledgeTags.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(analysis.knowledgeTags, id: \.self) {
                                    TagChip(text: $0)
                                }
                            }
                        }
                    }
                    if !analysis.trap.isEmpty {
                        Label(analysis.trap, systemImage: "exclamationmark.shield.fill")
                            .font(.callout)
                            .foregroundStyle(.pink)
                    }
                }
            }

            if analysis.actions.count > 1 {
                let extraActions = Array(analysis.actions.dropFirst())
                ExpandableAnalysisSection(
                    title: "更多行动",
                    systemImage: "figure.run",
                    identifier: "analysis.expand.actions",
                    isExpanded: Binding(
                        get: { vm.isExpanded(.trap) },
                        set: { _ in vm.toggle(.trap, record: record, storage: storage, settings: settings) }
                    )
                ) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(extraActions.indices, id: \.self) { index in
                            let action = extraActions[index]
                            VStack(alignment: .leading, spacing: 4) {
                                Text(action.action).font(.callout.weight(.medium))
                                if !action.trigger.isEmpty {
                                    Text("触发：\(action.trigger)").font(.caption).foregroundStyle(.secondary)
                                }
                                if !action.check.isEmpty {
                                    Text("自检：\(action.check)").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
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
                    Task { await vm.reanalyze(record: record, storage: storage, settings: settings) }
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
