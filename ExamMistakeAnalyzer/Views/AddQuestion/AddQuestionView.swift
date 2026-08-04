import SwiftUI
import SwiftData
import PhotosUI

/// 三步录题向导：导入 → 校对 → 保存。宽屏（iPad/macOS）改为左列表 + 右编辑器。
struct AddQuestionView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @EnvironmentObject private var settings: AppSettings

    @StateObject private var vm = AddQuestionViewModel()
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var showCamera = false
    @State private var cameraImage: PlatformImage?
    @State private var didLoadFixture = false
    @State private var draftSelection: Int?

    private var storage: StorageService { StorageService(context: modelContext) }

    var body: some View {
        #if os(macOS)
        content
            .frame(minWidth: 720, idealWidth: 860, minHeight: 700, idealHeight: 820)
            .onAppear(perform: loadUITestFixtureIfNeeded)
        #else
        NavigationStack {
            content
        }
        .onAppear(perform: loadUITestFixtureIfNeeded)
        #endif
    }

    @ViewBuilder
    private var content: some View {
        #if os(macOS)
        splitContent
        #else
        if horizontalSizeClass == .regular {
            splitContent
        } else {
            wizardContent
        }
        #endif
    }

    // MARK: - 窄屏三步向导（全屏，无嵌套 ScrollView + Form）

    private var wizardContent: some View {
        Group {
            switch vm.captureStep {
            case .importStep:
                QuestionImportStepView(
                    vm: vm,
                    photoItems: $photoItems,
                    onCamera: { showCamera = true },
                    onPickFiles: pickFiles,
                    onPaste: pasteImages
                )
            case .verify(let index):
                QuestionVerificationStepView(vm: vm, index: index)
            case .save:
                QuestionSaveStepView(vm: vm)
            }
        }
        .navigationTitle("添加错题")
        .inlineNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
        }
    }

    // MARK: - 宽屏：左列表 + 右编辑器

    private var splitContent: some View {
        HStack(spacing: 0) {
            List(selection: $draftSelection) {
                ForEach(Array(vm.drafts.enumerated()), id: \.element.id) { index, draft in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("第 \(index + 1) 题")
                        QuestionDraftStatusView(
                            draft: draft,
                            onRetryRecognition: {
                                Task { await vm.recognize(draft: draft, settings: settings) }
                            },
                            onCancelAnalysis: { vm.cancelAnalysis(recordID: draft.id) },
                            onRetryAnalysis: {}
                        )
                        .font(.caption2)
                    }
                    .tag(index)
                }
            }
            .frame(width: 220)
            .listStyle(.sidebar)

            Divider()

            if let selected = draftSelection, vm.drafts.indices.contains(selected) {
                QuestionDraftEditor(
                    draft: vm.drafts[selected],
                    retryDisabled: vm.isRecognizingBatch || vm.isSaving
                ) {
                    Task { await vm.recognize(draft: vm.drafts[selected], settings: settings) }
                }
            } else {
                QuestionImportStepView(
                    vm: vm,
                    photoItems: $photoItems,
                    onCamera: { showCamera = true },
                    onPickFiles: pickFiles,
                    onPaste: pasteImages
                )
            }

            Divider()

            VStack(spacing: 12) {
                Text("保存").font(.headline)
                QuestionSaveStepView(vm: vm, compact: true)
                Spacer()
            }
            .frame(width: 260)
            .padding()
        }
        .navigationTitle("添加错题")
        .inlineNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
        }
    }

    // MARK: - 导入动作

    private func appendImages(_ images: [PlatformImage]) {
        guard !images.isEmpty else { return }
        vm.addImages(images)
        guard settings.hasAPIKey else {
            vm.errorMessage = DeepSeekError.missingAPIKey.errorDescription
            return
        }
        Task {
            await vm.recognizeAll(settings: settings)
        }
    }

    private func pickFiles() {
        let images: [PlatformImage] = MacFilePanels.pickFiles(contentTypes: [.image])
            .compactMap { url -> PlatformImage? in
                guard let data = try? Data(contentsOf: url) else { return nil }
                return PlatformImage(data: data)
            }
        appendImages(images)
    }

    private func pasteImages() {
        #if os(iOS)
        let images = UIPasteboard.general.images ?? []
        guard !images.isEmpty else {
            vm.errorMessage = "剪贴板中没有图片"
            return
        }
        appendImages(images)
        #endif
    }

    // MARK: - UI 测试夹具

    private func loadUITestFixtureIfNeeded() {
        guard !didLoadFixture else { return }
        didLoadFixture = true
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-uiTesting"),
              let index = arguments.firstIndex(of: "-captureFixture"),
              arguments.count > index + 1,
              arguments[index + 1] == "mixed" else {
            return
        }
        #if DEBUG
        vm.loadCaptureFixtureMixed()
        #endif
    }
}
