import SwiftUI

/// 单题校对编辑器。由窄屏校对步骤和宽屏分栏共同复用。
struct QuestionDraftEditor: View {
    @ObservedObject var draft: QuestionDraft
    @Environment(\.appTheme) private var theme
    let retryDisabled: Bool
    let retry: () -> Void

    @State private var newTag = ""
    private let answerOptions = ["A", "B", "C", "D", "E"]

    var body: some View {
        Form {
            if let image = draft.image {
                Section("题目图片") {
                    Image(platform: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 240)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    recognitionStatus
                }
            } else {
                Section("识别状态") {
                    recognitionStatus
                }
            }

            Section("OCR 原文（可编辑）") {
                TextEditor(text: $draft.ocrRawText)
                    .frame(minHeight: 70)
            }

            Section("题干与选项") {
                TextEditor(text: $draft.questionStem)
                    .frame(minHeight: 70)
                labeledField("A", text: $draft.optionA)
                labeledField("B", text: $draft.optionB)
                labeledField("C", text: $draft.optionC)
                labeledField("D", text: $draft.optionD)
                labeledField("E（可选）", text: $draft.optionE)
                Picker("题型", selection: $draft.questionType) {
                    ForEach(QuestionType.allCases) { type in
                        Text(type.rawValue).tag(type)
                    }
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
                Text("正确答案")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                AnswerOptionPicker(options: answerOptions, selection: $draft.correctAnswer, tint: .green)
                Text("我的错误答案")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                AnswerOptionPicker(options: answerOptions, selection: $draft.userAnswer, tint: .red)
                Text("当时为什么选这个答案")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: $draft.userReason)
                    .frame(minHeight: 60)
            }

            Section("标签") {
                if !draft.tags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(draft.tags, id: \.self) { tag in
                                TagChip(text: tag) {
                                    draft.tags.removeAll { $0 == tag }
                                }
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
        .scrollContentBackground(.hidden)
        .background(theme.background)
    }

    @ViewBuilder
    private var sourceTraceStatus: some View {
        switch draft.sourceTraceResult.status {
        case .tracing:
            HStack {
                ProgressView()
                Text("正在搜索并核验原始发表页…")
            }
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
            Label("未配置搜索服务，保存后可在详情页重试", systemImage: "key")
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
            Label("等待识别或手动补录", systemImage: "clock")
                .foregroundStyle(.secondary)
        case .recognizing:
            HStack {
                ProgressView()
                Text("Vision OCR + AI 整理中…")
            }
        case .recognized:
            Label("识别完成", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .failed(let message):
            VStack(alignment: .leading, spacing: 6) {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.red)
                Button("重试本题", action: retry)
                    .disabled(retryDisabled || draft.image == nil)
            }
        }
    }

    private func labeledField(_ label: String, text: Binding<String>) -> some View {
        HStack(alignment: .top) {
            Text(label)
                .frame(width: 64, alignment: .leading)
                .foregroundStyle(.secondary)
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
