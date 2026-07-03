import SwiftUI
import SwiftData

/// 直接编辑已保存记录的字段。
struct EditQuestionView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Bindable var record: QuestionRecord

    @State private var newTag = ""
    private let answerOptions = ["A", "B", "C", "D", "E"]

    var body: some View {
        #if os(macOS)
        VStack(spacing: 0) {
            HStack {
                Text("编辑错题").font(.headline)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("关闭（Esc）")
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            Divider()
            formBody
                .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("完成") {
                    record.updatedAt = .now
                    try? modelContext.save()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Color.platformGroupedBackground)
        }
        .frame(minWidth: 640, idealWidth: 720, minHeight: 600, idealHeight: 760)
        #else
        NavigationStack {
            formBody
                .navigationTitle("编辑错题")
                .inlineNavigationTitle()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") {
                            record.updatedAt = .now
                            try? modelContext.save()
                            dismiss()
                        }
                    }
                }
        }
        #endif
    }

    private var formBody: some View {
        Form {
            Section("题干") {
                TextEditor(text: $record.questionStem).frame(minHeight: 80)
            }
            Section("选项") {
                field("A", $record.optionA)
                field("B", $record.optionB)
                field("C", $record.optionC)
                field("D", $record.optionD)
                field("E", Binding(
                    get: { record.optionE ?? "" },
                    set: { record.optionE = $0.isEmpty ? nil : $0 }
                ))
            }
            Section("分类") {
                Picker("题型", selection: $record.typeEnum) {
                    ForEach(QuestionType.allCases) { Text($0.rawValue).tag($0) }
                }
                Stepper("难度：\(record.difficulty) 星", value: $record.difficulty, in: 1...5)
            }
            Section("作答") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("正确答案").font(.caption).foregroundStyle(.secondary)
                    AnswerOptionPicker(options: answerOptions, selection: $record.correctAnswer, tint: .green)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("我的答案").font(.caption).foregroundStyle(.secondary)
                    AnswerOptionPicker(options: answerOptions, selection: $record.userAnswer, tint: .red)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("选择理由").font(.caption).foregroundStyle(.secondary)
                    TextEditor(text: $record.userReason).frame(minHeight: 60)
                }
            }
            Section("标签") {
                if !record.tags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(record.tags, id: \.self) { tag in
                                TagChip(text: tag) { record.tags.removeAll { $0 == tag } }
                            }
                        }
                    }
                }
                HStack {
                    TextField("添加标签", text: $newTag).onSubmit(commitTag)
                    Button("添加", action: commitTag)
                        .disabled(newTag.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func field(_ label: String, _ text: Binding<String>) -> some View {
        HStack(alignment: .top) {
            Text(label).frame(width: 28, alignment: .leading).foregroundStyle(.secondary)
            TextField("选项内容", text: text, axis: .vertical)
        }
    }

    private func commitTag() {
        let tag = newTag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tag.isEmpty, !record.tags.contains(tag) else { return }
        record.tags.append(tag)
        newTag = ""
    }
}
