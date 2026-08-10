import SwiftUI
import PhotosUI

/// 录题入口：所有设备统一使用聚焦式分步流程，避免把导入、编辑与保存挤在同一页。
struct AddQuestionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var composition: AppComposition

    @StateObject private var vm = AddQuestionViewModel()
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var showCamera = false
    @State private var cameraImage: PlatformImage?
    @State private var didLoadFixture = false
    @State private var didConfigure = false
    @State private var didRestoreDraft = false
    @State private var showCancelConfirmation = false

    var body: some View {
        Group {
            #if os(macOS)
            content
                .frame(minWidth: 720, idealWidth: 860, minHeight: 700, idealHeight: 820)
            #else
            NavigationStack {
                content
            }
            .sheet(isPresented: $showCamera) {
                CameraPicker(image: $cameraImage)
                    .ignoresSafeArea()
            }
            .onChange(of: cameraImage) { _, image in
                guard let image else { return }
                appendImages([image])
                cameraImage = nil
            }
            #endif
        }
        .onAppear(perform: bootstrap)
        .onChange(of: photoItems) { _, items in
            Task { await loadPhotos(items) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                _ = vm.persistCaptureDraftImmediately()
            }
        }
        .interactiveDismissDisabled(!vm.drafts.isEmpty)
        .alert("保留本次录题？", isPresented: $showCancelConfirmation) {
            Button("保存草稿并退出") {
                if vm.persistCaptureDraftImmediately() {
                    dismiss()
                }
            }
            Button("放弃并退出", role: .destructive) {
                vm.discardCaptureDraft()
                dismiss()
            }
            Button("继续填写", role: .cancel) {}
        } message: {
            Text("当前图片、识别结果和作答内容都可以保存为草稿，下次进入会自动恢复。")
        }
    }

    private func bootstrap() {
        if !didConfigure {
            didConfigure = true
            vm.configure(from: composition)
        }
        guard !didRestoreDraft else { return }
        didRestoreDraft = true
        vm.enableDraftPersistence()
        if loadUITestFixtureIfNeeded() { return }
        if vm.restoreCaptureDraft(),
           vm.hasPendingRecognitionAfterRestore,
           settings.hasAPIKey {
            Task { await vm.recognizeAll(settings: settings) }
        }
    }

    @ViewBuilder
    private var content: some View {
        wizardContent
    }

    // MARK: - 聚焦式分步流程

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
            case .answer(let index):
                QuestionAnswerStepView(vm: vm, index: index)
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
                Button("取消", action: requestCancellation)
            }
        }
    }

    // MARK: - 导入动作

    private func appendImages(_ images: [PlatformImage]) {
        guard !images.isEmpty else { return }
        let firstNewIndex = vm.drafts.count
        vm.addImages(images)
        vm.beginAnswering(at: firstNewIndex)
        guard settings.hasAPIKey else {
            vm.errorMessage = DeepSeekError.missingAPIKey.errorDescription
            return
        }
        Task {
            await vm.recognizeAll(settings: settings)
        }
    }

    private func pickFiles() {
        #if os(macOS)
        let images: [PlatformImage] = MacFilePanels.pickFiles(contentTypes: [.image])
            .compactMap { url -> PlatformImage? in
                guard let data = try? Data(contentsOf: url) else { return nil }
                return PlatformImage(data: data)
            }
        appendImages(images)
        #endif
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

    // MARK: - UI 测试夹具

    @discardableResult
    private func loadUITestFixtureIfNeeded() -> Bool {
        guard !didLoadFixture else { return false }
        didLoadFixture = true
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-uiTesting"),
              let index = arguments.firstIndex(of: "-captureFixture"),
              arguments.count > index + 1,
              arguments[index + 1] == "mixed" else {
            return false
        }
        #if DEBUG
        vm.loadCaptureFixtureMixed()
        #endif
        return true
    }

    private func requestCancellation() {
        guard !vm.drafts.isEmpty else {
            dismiss()
            return
        }
        _ = vm.persistCaptureDraftImmediately()
        showCancelConfirmation = true
    }
}
