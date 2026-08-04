import SwiftUI
import PhotosUI

/// 第一步：导入（相册 / 拍照 / 粘贴 / 手动录入）。
struct QuestionImportStepView: View {
    @ObservedObject var vm: AddQuestionViewModel
    @Binding var photoItems: [PhotosPickerItem]
    let onCamera: () -> Void
    let onPickFiles: () -> Void
    let onPaste: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("添加错题")
                    .font(.headline)
                    .accessibilityIdentifier("capture.title")

                CardContainer {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("选择导入方式").font(.subheadline.weight(.semibold))
                        PhotosPicker(
                            selection: $photoItems,
                            maxSelectionCount: 50,
                            selectionBehavior: .ordered,
                            matching: .images
                        ) {
                            Label("批量选择图片", systemImage: "photo.on.rectangle.angled")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(vm.isRecognizingBatch || vm.isSaving)

                        #if os(iOS)
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button {
                                onCamera()
                            } label: {
                                Label("拍照", systemImage: "camera")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }
                        Button {
                            onPaste()
                        } label: {
                            Label("粘贴图片", systemImage: "doc.on.clipboard")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        #else
                        Button {
                            onPickFiles()
                        } label: {
                            Label("批量选择文件", systemImage: "folder")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        #endif

                        Button {
                            vm.drafts.append(QuestionDraft(image: nil))
                        } label: {
                            Label("手动录入", systemImage: "keyboard")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }

                if !vm.drafts.isEmpty {
                    CardContainer {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("已导入 \(vm.drafts.count) 题")
                                .font(.subheadline.weight(.semibold))
                            if vm.isRecognizingBatch {
                                ProgressView(
                                    value: Double(vm.recognitionProgress),
                                    total: Double(max(vm.drafts.count, 1))
                                )
                                Text("正在识别第 \(min(vm.recognitionProgress + 1, vm.drafts.count))/\(vm.drafts.count) 题")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Button {
                                vm.beginVerification()
                            } label: {
                                Label("开始校对", systemImage: "pencil.and.outline")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            .accessibilityIdentifier("capture.next")
                        }
                    }
                }

                if let error = vm.errorMessage {
                    Text(error)
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            }
            .padding()
        }
    }
}
