import SwiftUI
import SwiftData

/// 直接编辑已保存记录的字段。
struct EditQuestionView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appTheme) private var theme
    @Bindable var record: QuestionRecord

    @State private var newTag = ""
    @State private var saveError: String?
    @State private var original: QuestionEditSnapshot?
    @State private var didSave = false
    private let answerOptions = ["A", "B", "C", "D", "E"]

    var body: some View {
        Group {
        #if os(macOS)
        VStack(spacing: 0) {
            HStack {
                Text("编辑错题").font(.headline)
                Spacer()
                Button {
                    cancel()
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
                Button("取消") { cancel() }
                    .keyboardShortcut(.cancelAction)
                Button("完成") {
                    save()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(theme.background)
        }
        .frame(minWidth: 640, idealWidth: 720, minHeight: 600, idealHeight: 760)
        #else
        NavigationStack {
            formBody
                .navigationTitle("编辑错题")
                .inlineNavigationTitle()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") { cancel() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") {
                            save()
                        }
                    }
                }
        }
        #endif
        }
        .onAppear {
            if original == nil { original = QuestionEditSnapshot(record: record) }
        }
        .onDisappear {
            if !didSave { original?.restore(to: record) }
        }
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
            if let saveError {
                Section {
                    Text(saveError)
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(theme.background)
    }

    private func invalidateTraceIfNeeded() {
        if record.sourceTraceV2Artifact != nil,
           !SourceTraceCoordinator.canReuseV2Artifact(for: record) {
            record.invalidateSourceTraceV2()
        }
    }

    private func save() {
        invalidateTraceIfNeeded()
        record.updatedAt = .now
        do {
            try modelContext.save()
            saveError = nil
            didSave = true
            dismiss()
        } catch {
            saveError = "保存失败：\(error.localizedDescription)"
        }
    }

    private func cancel() {
        original?.restore(to: record)
        dismiss()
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

private struct QuestionEditSnapshot {
    let updatedAt: Date
    let questionStem: String
    let optionA: String
    let optionB: String
    let optionC: String
    let optionD: String
    let optionE: String?
    let questionType: String
    let difficulty: Int
    let correctAnswer: String
    let userAnswer: String
    let userReason: String
    let tags: [String]
    let sourceTraceResult: SourceTraceResult
    let sourceTraceV2Artifact: SourceTraceArtifactV2?
    let sourceTraceSchemaVersion: Int
    let sourceTracePipelineVersion: String
    let sourceTraceUpdatedAt: Date?

    init(record: QuestionRecord) {
        updatedAt = record.updatedAt
        questionStem = record.questionStem
        optionA = record.optionA
        optionB = record.optionB
        optionC = record.optionC
        optionD = record.optionD
        optionE = record.optionE
        questionType = record.questionType
        difficulty = record.difficulty
        correctAnswer = record.correctAnswer
        userAnswer = record.userAnswer
        userReason = record.userReason
        tags = record.tags
        sourceTraceResult = record.sourceTraceResult
        sourceTraceV2Artifact = record.sourceTraceV2Artifact
        sourceTraceSchemaVersion = record.sourceTraceSchemaVersion
        sourceTracePipelineVersion = record.sourceTracePipelineVersion
        sourceTraceUpdatedAt = record.sourceTraceUpdatedAt
    }

    func restore(to record: QuestionRecord) {
        record.updatedAt = updatedAt
        record.questionStem = questionStem
        record.optionA = optionA
        record.optionB = optionB
        record.optionC = optionC
        record.optionD = optionD
        record.optionE = optionE
        record.questionType = questionType
        record.difficulty = difficulty
        record.correctAnswer = correctAnswer
        record.userAnswer = userAnswer
        record.userReason = userReason
        record.tags = tags
        record.applySourceTrace(sourceTraceResult)
        record.sourceTraceV2Artifact = sourceTraceV2Artifact
        record.sourceTraceSchemaVersion = sourceTraceSchemaVersion
        record.sourceTracePipelineVersion = sourceTracePipelineVersion
        record.sourceTraceUpdatedAt = sourceTraceUpdatedAt
        record.updatedAt = updatedAt
    }
}
