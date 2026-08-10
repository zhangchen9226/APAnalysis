import SwiftUI

/// 图片导入后的主操作页：只填写答案和作答理由，识别在后台继续。
struct QuestionAnswerStepView: View {
    private struct RecognizedOption: Identifiable {
        let label: String
        let text: String
        var id: String { label }
    }

    @ObservedObject var vm: AddQuestionViewModel
    @EnvironmentObject private var settings: AppSettings
    let index: Int

    private let answerOptions = ["A", "B", "C", "D", "E"]

    private var draft: QuestionDraft? {
        vm.drafts.indices.contains(index) ? vm.drafts[index] : nil
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if let draft {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        questionSummary(draft)
                        answerSection(draft)
                        if let error = vm.errorMessage {
                            Text(error)
                                .font(.callout)
                                .foregroundStyle(.red)
                        }
                    }
                    .padding()
                }
            } else {
                ContentUnavailableView("没有可填写的题目", systemImage: "doc.text")
            }
        }
        .safeAreaInset(edge: .bottom) {
            bottomBar
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("填写作答信息")
                .font(.headline)
                .accessibilityIdentifier("capture.title")
            Spacer()
            Text("第 \(index + 1)/\(vm.drafts.count) 题")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("检查") {
                vm.goToSaveStep()
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("capture.saveStep")
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
    }

    private func questionSummary(_ draft: QuestionDraft) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    recognitionStatus(draft)
                    Spacer()
                    Button("修改题干/选项") {
                        vm.goToVerify(at: index)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("capture.editQuestion")
                }

                if let image = draft.image {
                    Image(platform: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 120)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                if draft.hasQuestionStem {
                    Text("题干")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(draft.questionStem)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    let options = recognizedOptions(draft)
                    if !options.isEmpty {
                        Divider()
                        Text("选项")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(options) { option in
                                HStack(alignment: .top, spacing: 10) {
                                    Text(option.label)
                                        .font(.caption.weight(.bold))
                                        .frame(width: 24, height: 24)
                                        .background(Color.accentColor.opacity(0.12))
                                        .foregroundStyle(Color.accentColor)
                                        .clipShape(Circle())
                                    Text(option.text)
                                        .font(.callout)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                    }
                } else if draft.recognitionState == .recognizing {
                    Text("题目正在后台识别，你可以先选择答案；识别完成后题干会自动显示。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Text("尚无题干，请进入“修改题干/选项”手动补录。")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
            }
        }
    }

    private func answerSection(_ draft: QuestionDraft) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text("正确答案")
                    .font(.subheadline.weight(.semibold))
                AnswerOptionPicker(
                    options: answerOptions,
                    selection: Binding(
                        get: { draft.correctAnswer },
                        set: { draft.correctAnswer = $0 }
                    ),
                    tint: .green
                )
                .accessibilityIdentifier("capture.correctAnswer")
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("本次选择")
                    .font(.subheadline.weight(.semibold))
                AnswerOptionPicker(
                    options: answerOptions,
                    selection: Binding(
                        get: { draft.userAnswer },
                        set: { draft.userAnswer = $0 }
                    ),
                    tint: .red
                )
                .accessibilityIdentifier("capture.userAnswer")
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("选择理由")
                    .font(.subheadline.weight(.semibold))
                Text("记录当时的判断依据，忘记了可以留空。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: Binding(
                    get: { draft.userReason },
                    set: { draft.userReason = $0 }
                ))
                    .frame(minHeight: 150)
                    .padding(8)
                    .background(Color.platformTertiaryFill)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .accessibilityIdentifier("capture.userReason")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func recognizedOptions(_ draft: QuestionDraft) -> [RecognizedOption] {
        [
            RecognizedOption(label: "A", text: draft.optionA),
            RecognizedOption(label: "B", text: draft.optionB),
            RecognizedOption(label: "C", text: draft.optionC),
            RecognizedOption(label: "D", text: draft.optionD),
            RecognizedOption(label: "E", text: draft.optionE)
        ].filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    @ViewBuilder
    private func recognitionStatus(_ draft: QuestionDraft) -> some View {
        switch draft.recognitionState {
        case .pending:
            if draft.image == nil {
                Label("手动录入", systemImage: "keyboard")
                    .foregroundStyle(.secondary)
            } else {
                Label("等待识别", systemImage: "clock")
                    .foregroundStyle(.secondary)
            }
        case .recognizing:
            HStack(spacing: 8) {
                ProgressView()
                Text("后台识别中")
                    .foregroundStyle(.secondary)
            }
        case .recognized:
            Label("题目已识别", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .failed:
            Button {
                Task { await vm.recognize(draft: draft, settings: settings) }
            } label: {
                Label("识别失败，点此重试", systemImage: "arrow.clockwise")
            }
            .disabled(draft.image == nil || vm.isRecognizingBatch)
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            Button {
                vm.goToPreviousAnswer()
            } label: {
                Label(index == 0 ? "重新选题" : "上一题", systemImage: "chevron.left")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("capture.previous")

            Button {
                vm.goToNextAnswer()
            } label: {
                Label(
                    nextButtonTitle,
                    systemImage: "chevron.right"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("capture.next")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var nextButtonTitle: String {
        let isReady = draft?.hasQuestionStem == true && draft?.hasAnswerSelection == true
        if !isReady {
            return vm.drafts.indices.last == index ? "稍后处理并检查" : "稍后处理"
        }
        return vm.drafts.indices.last == index ? "检查并保存" : "下一题"
    }
}
