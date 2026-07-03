import SwiftUI
import SwiftData
import PhotosUI

struct AddQuestionView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettings

    @StateObject private var vm = AddQuestionViewModel()

    @State private var photoItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var newTag = ""
    @State private var savedRecord: QuestionRecord?
    @State private var showAnalysisDone = false

    private let answerOptions = ["A", "B", "C", "D", "E"]

    var body: some View {
        #if os(macOS)
        VStack(spacing: 0) {
            macHeader
            Divider()
            Form {
                imageSection
                ocrSection
                editSection
                answerSection
                tagsSection
                if let error = vm.errorMessage {
                    Section { Text(error).foregroundStyle(.red).font(.callout) }
                }
            }
            .formStyle(.grouped)
            Divider()
            macFooter
        }
        .frame(minWidth: 640, idealWidth: 720, minHeight: 640, idealHeight: 780)
        .onChange(of: photoItem) { _, newItem in
            Task { await loadPhoto(newItem) }
        }
        .alert("AI 分析完成", isPresented: $showAnalysisDone) {
            Button("好的") { dismiss() }
        } message: {
            Text("分析结果已保存到该错题，可在详情页查看。")
        }
        #else
        NavigationStack {
            Form {
                imageSection
                ocrSection
                editSection
                answerSection
                tagsSection
                if let error = vm.errorMessage {
                    Section { Text(error).foregroundStyle(.red).font(.callout) }
                }
            }
            .navigationTitle("添加错题")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save(thenAnalyze: false) }
                        .disabled(!vm.canSave)
                }
            }
            .sheet(isPresented: $showCamera) {
                CameraPicker(image: $vm.image).ignoresSafeArea()
            }
            .onChange(of: photoItem) { _, newItem in
                Task { await loadPhoto(newItem) }
            }
            .alert("AI 分析完成", isPresented: $showAnalysisDone) {
                Button("好的") { dismiss() }
            } message: {
                Text("分析结果已保存到该错题，可在详情页查看。")
            }
        }
        #endif
    }

    #if os(macOS)
    private var macHeader: some View {
        HStack {
            Text("添加错题").font(.headline)
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("关闭（Esc）")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var macFooter: some View {
        HStack {
            Spacer()
            Button("取消") { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button("保存") { save(thenAnalyze: false) }
                .keyboardShortcut(.defaultAction)
                .disabled(!vm.canSave)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.platformGroupedBackground)
    }
    #endif

    // MARK: - 图片
    private var imageSection: some View {
        Section("题目图片") {
            if let image = vm.image {
                Image(platform: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 260)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                #if os(macOS)
                // macOS：图片拖入区域
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                    VStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.down").font(.title2)
                        Text("拖拽题目图片到此处").font(.callout)
                    }
                    .foregroundStyle(.secondary)
                }
                .frame(height: 120)
                .onDrop(of: [.fileURL, .image], isTargeted: nil) { providers in
                    handleDrop(providers)
                }
                #endif
            }
            // 每个控件独立成行 + .borderless，避免 Form 行级点击把「相册选择」误触发成「拍照」
            PhotosPicker(selection: $photoItem, matching: .images) {
                Label("相册选择", systemImage: "photo.on.rectangle")
            }
            .buttonStyle(.borderless)

            #if os(iOS)
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { showCamera = true } label: {
                    Label("拍照", systemImage: "camera")
                }
                .buttonStyle(.borderless)
            }
            #elseif os(macOS)
            Button {
                if let url = MacFilePanels.pickFile(contentTypes: [.image]),
                   let data = try? Data(contentsOf: url),
                   let img = PlatformImage(data: data) {
                    vm.image = img
                }
            } label: {
                Label("从文件选择…", systemImage: "folder")
            }
            .buttonStyle(.borderless)
            #endif

            if vm.image != nil {
                Button {
                    Task { await vm.runOCR() }
                } label: {
                    if vm.isRecognizing {
                        HStack { ProgressView(); Text("本地识别中…") }
                    } else {
                        Label("本地识别（Vision）", systemImage: "text.viewfinder")
                    }
                }
                .buttonStyle(.borderless)
                .disabled(vm.isRecognizing || vm.isAIRecognizing)

                Button {
                    Task { await vm.runSmartRecognize(settings: settings) }
                } label: {
                    if vm.isAIRecognizing {
                        HStack { ProgressView(); Text("AI 整理中…") }
                    } else {
                        Label("智能识别（Vision + DeepSeek 拆分）", systemImage: "sparkles.rectangle.stack")
                    }
                }
                .buttonStyle(.borderless)
                .disabled(vm.isRecognizing || vm.isAIRecognizing)
            }
        }
    }

    // MARK: - OCR 原文
    private var ocrSection: some View {
        Section {
            TextEditor(text: $vm.ocrRawText)
                .frame(minHeight: 80)
            Button {
                vm.reparse()
            } label: {
                Label("本地拆分题干和选项", systemImage: "arrow.triangle.branch")
            }
            .buttonStyle(.borderless)
            .disabled(vm.ocrRawText.isEmpty)

            Button {
                Task { await vm.runSmartRecognize(settings: settings) }
            } label: {
                if vm.isAIRecognizing {
                    HStack { ProgressView(); Text("AI 整理中…") }
                } else {
                    Label("AI 整理拆分（DeepSeek）", systemImage: "sparkles")
                }
            }
            .buttonStyle(.borderless)
            .disabled(vm.ocrRawText.isEmpty || vm.isAIRecognizing)
        } header: {
            Text("OCR 识别原文（可编辑）")
        } footer: {
            Text("可手动修改文字后，用「AI 整理拆分」让 DeepSeek 重新分好题干与选项。")
        }
    }

    // MARK: - 编辑题干/选项
    private var editSection: some View {
        Section("题干与选项") {
            VStack(alignment: .leading, spacing: 4) {
                Text("题干").font(.caption).foregroundStyle(.secondary)
                TextEditor(text: $vm.questionStem).frame(minHeight: 60)
            }
            labeledField("A", text: $vm.optionA)
            labeledField("B", text: $vm.optionB)
            labeledField("C", text: $vm.optionC)
            labeledField("D", text: $vm.optionD)
            labeledField("E（可选）", text: $vm.optionE)

            Picker("题型", selection: $vm.questionType) {
                ForEach(QuestionType.allCases) { Text($0.rawValue).tag($0) }
            }
            Stepper("难度：\(vm.difficulty) 星", value: $vm.difficulty, in: 1...5)
        }
    }

    private func labeledField(_ label: String, text: Binding<String>) -> some View {
        HStack(alignment: .top) {
            Text(label).frame(width: 56, alignment: .leading).foregroundStyle(.secondary)
            TextField("选项内容", text: text, axis: .vertical)
        }
    }

    // MARK: - 答案与理由
    private var answerSection: some View {
        Section("作答信息") {
            VStack(alignment: .leading, spacing: 8) {
                Text("正确答案").font(.caption).foregroundStyle(.secondary)
                AnswerOptionPicker(options: answerOptions, selection: $vm.correctAnswer, tint: .green)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("我的错误答案").font(.caption).foregroundStyle(.secondary)
                AnswerOptionPicker(options: answerOptions, selection: $vm.userAnswer, tint: .red)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("当时为什么选这个答案").font(.caption).foregroundStyle(.secondary)
                TextEditor(text: $vm.userReason).frame(minHeight: 60)
            }
        }
    }

    // MARK: - 标签
    private var tagsSection: some View {
        Section("标签") {
            if !vm.tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(vm.tags, id: \.self) { tag in
                            TagChip(text: tag) { vm.removeTag(tag) }
                        }
                    }
                }
            }
            HStack {
                TextField("添加标签，如：成语、增长率", text: $newTag)
                    .onSubmit { commitTag() }
                Button("添加") { commitTag() }
                    .disabled(newTag.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            Button {
                save(thenAnalyze: true)
            } label: {
                if vm.isAnalyzing {
                    HStack { ProgressView(); Text("AI 分析中…") }
                } else {
                    Label("保存并 AI 分析", systemImage: "sparkles")
                }
            }
            .disabled(!vm.canSave || vm.isAnalyzing)
        }
    }

    // MARK: - 动作
    private func commitTag() {
        vm.addTag(newTag)
        newTag = ""
    }

    private func loadPhoto(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        if let data = try? await item.loadTransferable(type: Data.self),
           let img = PlatformImageBridge.image(from: data) {
            vm.image = img
        }
    }

    #if os(macOS)
    /// 处理拖入：文件 URL 或直接的图像数据
    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        if provider.canLoadObject(ofClass: URL.self) {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url,
                      let data = try? Data(contentsOf: url),
                      let img = PlatformImage(data: data) else { return }
                Task { @MainActor in vm.image = img }
            }
            return true
        }
        provider.loadDataRepresentation(forTypeIdentifier: "public.image") { data, _ in
            guard let data, let img = PlatformImage(data: data) else { return }
            Task { @MainActor in vm.image = img }
        }
        return true
    }
    #endif

    private func save(thenAnalyze: Bool) {
        guard let record = vm.makeRecordForSaving() else { return }
        let storage = StorageService(context: modelContext)
        storage.insert(record)
        savedRecord = record

        if thenAnalyze {
            Task {
                await vm.analyze(record: record, settings: settings, storage: storage)
                if vm.errorMessage == nil {
                    showAnalysisDone = true
                }
            }
        } else {
            dismiss()
        }
    }
}

#Preview {
    AddQuestionView()
        .environmentObject(AppSettings())
        .modelContainer(for: QuestionRecord.self, inMemory: true)
}
