import SwiftUI
import SwiftData

/// 套卷复盘编辑器：模块统计内联校验、实时汇总。
struct ExamPaperReviewEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @StateObject private var vm = ExamPaperReviewViewModel()

    private var eventStore: StudyEventStore { StudyEventStore(context: modelContext) }

    var body: some View {
        Form {
            Section("基本信息") {
                TextField("套卷名称", text: $vm.paperName)
                TextField("考试类型", text: $vm.examType)
                DatePicker("考试日期", selection: $vm.dateTaken, displayedComponents: .date)
                Stepper("总分 \(vm.totalScore)", value: $vm.totalScore, in: 0...300)
                Stepper("总用时 \(vm.totalTimeMinutes) 分钟", value: $vm.totalTimeMinutes, in: 0...240)
            }
            Section("模块统计") {
                ForEach(vm.moduleEntries.indices, id: \.self) { index in
                    moduleRow(index)
                }
            }
            Section("错因统计") {
                Stepper("知识盲区 \(vm.knowledgeGapCount)", value: $vm.knowledgeGapCount, in: 0...200)
                Stepper("方法不熟 \(vm.methodUnfamiliarCount)", value: $vm.methodUnfamiliarCount, in: 0...200)
                Stepper("粗心 \(vm.carelessCount)", value: $vm.carelessCount, in: 0...200)
                Stepper("时间不足 \(vm.timeShortageCount)", value: $vm.timeShortageCount, in: 0...200)
            }
            Section("备注") {
                TextEditor(text: $vm.notes)
                    .frame(minHeight: 80)
            }
            Section("下套目标") {
                Stepper(
                    "正确率目标 \(Int(vm.nextAccuracyTarget * 100))%",
                    value: $vm.nextAccuracyTarget,
                    in: 0.1...1.0,
                    step: 0.01
                )
                Stepper(
                    "速度目标 \(Int(vm.nextTimeTargetSecondsPerQuestion)) 秒/题",
                    value: $vm.nextTimeTargetSecondsPerQuestion,
                    in: 10...300,
                    step: 5
                )
            }
            Section {
                Button {
                    do {
                        try vm.save(into: modelContext, eventStore: eventStore)
                    } catch {
                        vm.saveError = error.localizedDescription
                    }
                } label: {
                    Text("保存套卷复盘")
                }
                .disabled(!ExamPaperReviewAnalyzer.validate(vm.draft).isEmpty)
                if let message = vm.savedMessage {
                    Text(message).foregroundStyle(.green)
                }
                if !vm.validationErrors.isEmpty {
                    Text(vm.validationErrors.map(\.description).joined(separator: "、"))
                        .foregroundStyle(.red)
                }
                if let saveError = vm.saveError {
                    Text("保存失败：\(saveError)").foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("新建套卷复盘")
    }

    private func moduleRow(_ index: Int) -> some View {
        let entry = vm.moduleEntries[index]
        return VStack(alignment: .leading, spacing: 6) {
            Text(entry.module.rawValue).font(.subheadline.weight(.semibold))
            HStack {
                Stepper("题数 \(entry.questionCount)", value: binding(index: index, keyPath: \.questionCount), in: 0...200)
            }
            HStack {
                Stepper("正确 \(entry.correctCount)", value: binding(index: index, keyPath: \.correctCount), in: 0...200)
            }
            HStack {
                Stepper("用时 \(entry.timeMinutes)", value: binding(index: index, keyPath: \.timeMinutes), in: 0...240)
            }
        }
        .padding(.vertical, 4)
    }

    private func binding(
        index: Int,
        keyPath: WritableKeyPath<ExamPaperModuleEntry, Int>
    ) -> Binding<Int> {
        Binding(
            get: { vm.moduleEntries[index][keyPath: keyPath] },
            set: { newValue in
                var entry = vm.moduleEntries[index]
                entry[keyPath: keyPath] = newValue
                vm.moduleEntries[index] = entry
                _ = vm.validate()
            }
        )
    }
}

private extension ExamPaperValidationError {
    var description: String {
        switch self {
        case .correctExceedsQuestions(let module): "\(module)正确数超过题数"
        case .negativeTime: "时间不能为负"
        case .moduleTotalsMismatch: "模块用时合计与总用时不一致"
        case .causeCountExceedsIncorrect: "错因合计超过错题数"
        case .emptyPaperCannotBeComplete: "空套卷不能标记完成"
        }
    }
}
