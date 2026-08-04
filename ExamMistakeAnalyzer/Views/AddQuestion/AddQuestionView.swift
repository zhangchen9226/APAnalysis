import SwiftUI
import SwiftData
import PhotosUI

struct AddQuestionView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettings

    @StateObject private var vm = AddQuestionViewModel()
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var selection: UUID?
    @State private var showCamera = false
    @State private var cameraImage: PlatformImage?
    @State private var resultMessage: String?

    var body: some View {
        #if os(macOS)
        content
            .frame(minWidth: 720, idealWidth: 820, minHeight: 700, idealHeight: 820)
        #else
        NavigationStack { content }
        #endif
    }

    private var content: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if vm.drafts.isEmpty {
                ScrollView { importCard.padding() }
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        importCard
                        progressCard
                        thumbnailStrip
                    }
                    .padding()
                }
                .frame(maxHeight: 260)
                Divider()
                draftPager
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                actionCard.padding(.horizontal).padding(.vertical, 8)
            }
        }
        .navigationTitle("批量添加错题")
        .inlineNavigationTitle()
        .sheet(isPresented: $showCamera) {
            #if os(iOS)
            CameraPicker(image: $cameraImage).ignoresSafeArea()
            #endif
        }
        .onChange(of: cameraImage) { _, image in
            guard let image else { return }
            appendImages([image])
            cameraImage = nil
        }
        .onChange(of: photoItems) { _, items in
            Task { await loadPhotos(items) }
        }
        .alert("批量分析完成", isPresented: Binding(
            get: { resultMessage != nil },
            set: { if !$0 { resultMessage = nil; dismiss() } }
        )) {
            Button("好的") { resultMessage = nil; dismiss() }
        } message: {
            Text(resultMessage ?? "")
        }
    }

    private var header: some View {
        HStack {
            Text("批量添加错题").font(.headline)
            Spacer()
            Button("取消") { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var importCard: some View {
        GroupBox("题目图片") {
            VStack(alignment: .leading, spacing: 10) {
                Text("暂按一张图片对应一道题，选择顺序即题目顺序。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack {
                    PhotosPicker(
                        selection: $photoItems,
                        maxSelectionCount: 50,
                        selectionBehavior: .ordered,
                        matching: .images
                    ) {
                        Label("批量选择图片", systemImage: "photo.on.rectangle.angled")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(vm.isRecognizingBatch || vm.isAnalyzing)

                    #if os(iOS)
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button { showCamera = true } label: {
                            Label("拍照", systemImage: "camera")
                        }
                        .buttonStyle(.bordered)
                        .disabled(vm.isRecognizingBatch || vm.isAnalyzing)
                    }
                    #else
                    Button {
                        let images: [PlatformImage] = MacFilePanels.pickFiles(contentTypes: [.image]).compactMap { url -> PlatformImage? in
                            guard let data = try? Data(contentsOf: url) else { return nil }
                            return PlatformImage(data: data)
                        }
                        appendImages(images)
                    } label: {
                        Label("批量选择文件", systemImage: "folder")
                    }
                    .buttonStyle(.bordered)
                    .disabled(vm.isRecognizingBatch || vm.isAnalyzing)
                    #endif
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var progressCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("共 \(vm.drafts.count) 题")
                    Spacer()
                    Text(recognitionSummary).foregroundStyle(.secondary)
                }
                if vm.isRecognizingBatch {
                    ProgressView(
                        value: Double(vm.recognitionProgress),
                        total: Double(max(vm.drafts.count, 1))
                    )
                    Text("正在识别第 \(min(vm.recognitionProgress + 1, vm.drafts.count))/\(vm.drafts.count) 题")
                        .font(.caption).foregroundStyle(.secondary)
                }
                recognitionButton
                if let error = vm.errorMessage {
                    Text(error).font(.callout).foregroundStyle(.red)
                }
            }
        }
    }

    private var recognitionButton: some View {
        Button {
            startRecognition()
        } label: {
            if vm.isRecognizingBatch {
                HStack { ProgressView(); Text("批量识别中…") }
            } else if vm.drafts.contains(where: { if case .failed = $0.recognitionState { true } else { false } }) {
                Label("重试失败题目", systemImage: "arrow.clockwise")
            } else {
                Label("批量智能识别", systemImage: "sparkles.rectangle.stack")
            }
        }
        .buttonStyle(.borderedProminent)
        .disabled(!vm.hasDraftsToRecognize || vm.isRecognizingBatch || vm.isAnalyzing)
    }

    private var thumbnailStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Array(vm.drafts.enumerated()), id: \.element.id) { index, draft in
                    Button { selection = draft.id } label: {
                        VStack(spacing: 4) {
                            if let image = draft.image {
                                Image(platform: image)
                                    .resizable().scaledToFill()
                                    .frame(width: 64, height: 48).clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 7))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 7)
                                            .stroke(selection == draft.id ? Color.accentColor : .clear, lineWidth: 2)
                                    }
                            } else {
                                Image(systemName: "doc.text")
                                    .frame(width: 64, height: 48)
                                    .background(Color.platformTertiaryFill)
                                    .clipShape(RoundedRectangle(cornerRadius: 7))
                            }
                            HStack(spacing: 3) {
                                Image(systemName: stateIcon(draft.recognitionState))
                                Text("\(index + 1)")
                            }
                            .font(.caption2)
                            .foregroundStyle(stateColor(draft.recognitionState))
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var draftPager: some View {
        VStack(spacing: 8) {
            HStack {
                #if os(macOS)
                Button { moveSelection(-1) } label: { Image(systemName: "chevron.left") }
                    .disabled(selectedIndex == 0)
                #endif
                Spacer()
                Text("第 \((selectedIndex ?? 0) + 1)/\(vm.drafts.count) 题")
                    .font(.headline)
                Spacer()
                #if os(macOS)
                Button { moveSelection(1) } label: { Image(systemName: "chevron.right") }
                    .disabled(selectedIndex == vm.drafts.count - 1)
                #endif
            }
            pagerContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal)
    }

    @ViewBuilder
    private var pagerContent: some View {
        #if os(iOS)
        TabView(selection: $selection) {
            ForEach(vm.drafts) { draft in
                QuestionDraftEditor(
                    draft: draft,
                    retryDisabled: vm.isRecognizingBatch || vm.isAnalyzing
                ) {
                    Task { await vm.recognize(draft: draft, settings: settings) }
                }
                .tag(Optional(draft.id))
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        #else
        if let selectedIndex {
            let draft = vm.drafts[selectedIndex]
            QuestionDraftEditor(
                draft: draft,
                retryDisabled: vm.isRecognizingBatch || vm.isAnalyzing
            ) {
                Task { await vm.recognize(draft: draft, settings: settings) }
            }
        }
        #endif
    }

    private var actionCard: some View {
        GroupBox {
            VStack(spacing: 10) {
                Button {
                    saveAndAnalyze()
                } label: {
                    if vm.isAnalyzing {
                        HStack {
                            ProgressView()
                            Text("批量分析 \(vm.analysisProgress)/\(vm.drafts.count)")
                        }
                    } else {
                        Label("保存并批量分析", systemImage: "wand.and.stars")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(!vm.canBatchAnalyze || vm.isRecognizingBatch || vm.isAnalyzing)

                if !vm.invalidDraftNumbers.isEmpty {
                    Text("请先完成第 \(vm.invalidDraftNumbers.map(String.init).joined(separator: "、")) 题的识别与题干设置")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var selectedIndex: Int? {
        guard let selection else { return nil }
        return vm.drafts.firstIndex { $0.id == selection }
    }

    private var recognitionSummary: String {
        let success = vm.drafts.filter { $0.recognitionState == .recognized }.count
        let failed = vm.drafts.filter { if case .failed = $0.recognitionState { true } else { false } }.count
        return "已识别 \(success) · 失败 \(failed)"
    }

    private func appendImages(_ images: [PlatformImage]) {
        guard !images.isEmpty else { return }
        guard settings.hasAPIKey else {
            vm.addImages(images)
            selection = selection ?? vm.drafts.first?.id
            vm.errorMessage = DeepSeekError.missingAPIKey.errorDescription
            return
        }
        Task {
            await vm.addAndRecognize(images, settings: settings)
            selection = selection ?? vm.drafts.first?.id
        }
    }

    private func startRecognition() {
        guard settings.hasAPIKey else {
            vm.errorMessage = DeepSeekError.missingAPIKey.errorDescription
            return
        }
        Task { await vm.recognizeAll(settings: settings) }
    }

    private func loadPhotos(_ items: [PhotosPickerItem]) async {
        var images: [PlatformImage] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = PlatformImageBridge.image(from: data) {
                images.append(image)
            }
        }
        appendImages(images)
        photoItems = []
    }

    private func moveSelection(_ offset: Int) {
        guard let selectedIndex else { return }
        let next = min(max(selectedIndex + offset, 0), vm.drafts.count - 1)
        selection = vm.drafts[next].id
    }

    private func saveAndAnalyze() {
        guard settings.hasAPIKey else {
            vm.errorMessage = DeepSeekError.missingAPIKey.errorDescription
            return
        }
        guard let records = vm.makeRecordsForSaving() else { return }
        let storage = StorageService(context: modelContext)
        storage.insert(records)
        Task {
            let summary = await vm.analyze(records: records, settings: settings, storage: storage)
            resultMessage = "成功分析 \(summary.successCount) 题，失败 \(summary.failureCount) 题。失败题已保存，可在详情页重新分析。"
        }
    }

    private func stateIcon(_ state: RecognitionState) -> String {
        switch state {
        case .pending: return "clock"
        case .recognizing: return "ellipsis.circle"
        case .recognized: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }

    private func stateColor(_ state: RecognitionState) -> Color {
        switch state {
        case .pending, .recognizing: return .secondary
        case .recognized: return .green
        case .failed: return .red
        }
    }
}

private struct QuestionDraftEditor: View {
    @ObservedObject var draft: QuestionDraft
    let retryDisabled: Bool
    let retry: () -> Void
    @State private var newTag = ""
    private let answerOptions = ["A", "B", "C", "D", "E"]

    var body: some View {
        Form {
            Section("题目图片") {
                if let image = draft.image {
                    Image(platform: image)
                        .resizable().scaledToFit()
                        .frame(maxHeight: 240).frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    Label("手动录入（无图片）", systemImage: "doc.text")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                }
                recognitionStatus
            }
            Section("OCR 原文（可编辑）") {
                TextEditor(text: $draft.ocrRawText).frame(minHeight: 70)
            }
            Section("题干与选项") {
                TextEditor(text: $draft.questionStem).frame(minHeight: 70)
                labeledField("A", text: $draft.optionA)
                labeledField("B", text: $draft.optionB)
                labeledField("C", text: $draft.optionC)
                labeledField("D", text: $draft.optionD)
                labeledField("E（可选）", text: $draft.optionE)
                Picker("题型", selection: $draft.questionType) {
                    ForEach(QuestionType.allCases) { Text($0.rawValue).tag($0) }
                }
                Stepper("难度：\(draft.difficulty) 星", value: $draft.difficulty, in: 1...5)
            }
            if draft.sourceTraceResult.status != .notApplicable,
               draft.sourceTraceResult.status != .pending {
                Section("文章来源溯源") {
                    sourceTraceStatus
                }
            }
            Section("作答信息") {
                Text("正确答案").font(.caption).foregroundStyle(.secondary)
                AnswerOptionPicker(options: answerOptions, selection: $draft.correctAnswer, tint: .green)
                Text("我的错误答案").font(.caption).foregroundStyle(.secondary)
                AnswerOptionPicker(options: answerOptions, selection: $draft.userAnswer, tint: .red)
                Text("当时为什么选这个答案").font(.caption).foregroundStyle(.secondary)
                TextEditor(text: $draft.userReason).frame(minHeight: 60)
            }
            Section("标签") {
                if !draft.tags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(draft.tags, id: \.self) { tag in
                                TagChip(text: tag) { draft.tags.removeAll { $0 == tag } }
                            }
                        }
                    }
                }
                HStack {
                    TextField("添加标签", text: $newTag)
                    Button("添加", action: addTag)
                        .disabled(newTag.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private var sourceTraceStatus: some View {
        switch draft.sourceTraceResult.status {
        case .tracing:
            HStack { ProgressView(); Text("正在搜索并核验原始发表页…") }
        case .confirmed:
            Label("已找到：\(draft.sourceTraceResult.sourceTitle)", systemImage: "checkmark.seal.fill")
                .foregroundStyle(.green)
            Text(draft.sourceTraceResult.sourceSiteName)
                .font(.caption)
                .foregroundStyle(.secondary)
        case .unconfirmed:
            Label("暂未找到证据充分的原始发表页", systemImage: "questionmark.circle")
                .foregroundStyle(.orange)
        case .missingConfiguration:
            Label("未配置百度搜索 Key，保存后可在详情页重试", systemImage: "key")
                .foregroundStyle(.orange)
        case .failed:
            Label("溯源失败，不影响保存", systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange)
        case .pending, .notApplicable:
            EmptyView()
        }
    }

    @ViewBuilder
    private var recognitionStatus: some View {
        switch draft.recognitionState {
        case .pending:
            Label("等待批量识别", systemImage: "clock").foregroundStyle(.secondary)
        case .recognizing:
            HStack { ProgressView(); Text("Vision OCR + DeepSeek 整理中…") }
        case .recognized:
            Label("识别完成", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed(let message):
            VStack(alignment: .leading, spacing: 6) {
                Text(message).font(.callout).foregroundStyle(.red)
                Button("重试本题", action: retry)
                    .disabled(retryDisabled)
            }
        }
    }

    private func labeledField(_ label: String, text: Binding<String>) -> some View {
        HStack(alignment: .top) {
            Text(label).frame(width: 64, alignment: .leading).foregroundStyle(.secondary)
            TextField("选项内容", text: text, axis: .vertical)
        }
    }

    private func addTag() {
        let tag = newTag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tag.isEmpty, !draft.tags.contains(tag) else { return }
        draft.tags.append(tag)
        newTag = ""
    }
}

#Preview {
    AddQuestionView()
        .environmentObject(AppSettings())
        .modelContainer(for: QuestionRecord.self, inMemory: true)
}
