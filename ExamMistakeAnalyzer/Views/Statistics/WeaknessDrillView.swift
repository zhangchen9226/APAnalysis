import SwiftUI
import SwiftData

struct WeaknessDrillView: View {
    @Query private var records: [QuestionRecord]
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var vm = WeaknessDrillViewModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                infoCard
                generateButton

                if let error = vm.errorMessage {
                    Text(error).foregroundStyle(.red).font(.callout)
                }

                if vm.isLoading {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("AI 正在根据你的薄弱环节出题，请稍候…")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                }

                if !vm.questions.isEmpty {
                    questionsCard
                } else if !vm.practiceContent.isEmpty {
                    practiceCard
                }
            }
            .padding()
        }
        .background(Color.platformGroupedBackground)
        .navigationTitle("薄弱专项训练")
        .inlineNavigationTitle()
    }

    private var infoCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 8) {
                Label("智能出题", systemImage: "brain.head.profile")
                    .font(.headline).foregroundStyle(.teal)
                let weakCount = records.filter { $0.masteryEnum != .mastered }.count
                Text("根据你的 \(weakCount) 道未掌握错题，AI 会分析你的薄弱知识点，针对性出最多 5 道练习题。")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private var generateButton: some View {
        Button {
            Task { await vm.generateV2(records: records, settings: settings) }
        } label: {
            Label("生成针对性练习题", systemImage: "sparkles")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(.teal)
        .controlSize(.large)
        .disabled(vm.isLoading || !settings.hasAPIKey || records.isEmpty)
    }

    private var practiceCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("练习题", systemImage: "doc.text")
                        .font(.headline).foregroundStyle(.teal)
                    Spacer()
                    Button {
                        Task { await vm.generateV2(records: records, settings: settings) }
                    } label: {
                        Label("换一批", systemImage: "arrow.triangle.2.circlepath")
                            .font(.caption)
                    }
                    .disabled(vm.isLoading)
                }
                Text(LocalizedStringKey(vm.practiceContent))
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
    }

    private var questionsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("练习题", systemImage: "doc.text")
                    .font(.headline)
                    .foregroundStyle(.teal)
                Spacer()
                Button {
                    Task { await vm.generateV2(records: records, settings: settings) }
                } label: {
                    Label("换一批", systemImage: "arrow.triangle.2.circlepath")
                        .font(.caption)
                }
                .disabled(vm.isLoading)
            }
            ForEach(vm.questions.indices, id: \.self) { index in
                questionCard(index)
            }
            if vm.questions.allSatisfy({ vm.submittedIDs.contains($0.id) }) {
                Button {
                    vm.finishSession()
                } label: {
                    Text("完成训练")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.teal)
            }
            if let result = vm.sessionResult {
                Text("本次正确 \(result.correctCount)/\(result.attemptedCount)")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.teal)
            }
        }
    }

    private func questionCard(_ index: Int) -> some View {
        let question = vm.questions[index]
        return CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                Text("第 \(index + 1) 题 · 目标错因：\(question.targetErrorCode)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("practice.question.\(index)")

                Text(question.stem)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)

                ForEach(question.options, id: \.self) { option in
                    Button {
                        vm.choose(option: option, for: index)
                    } label: {
                        HStack {
                            Text(option).font(.callout)
                            Spacer()
                            if vm.selection(for: index) == option {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.blue)
                            }
                        }
                        .padding(10)
                        .background(
                            vm.selection(for: index) == option
                                ? Color.blue.opacity(0.15)
                                : Color.platformTertiaryFill
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }

                if let answer = vm.visibleAnswer(for: index) {
                    HStack {
                        Text("正确答案：\(answer)")
                            .font(.callout.weight(.semibold))
                        Spacer()
                        Text(vm.selection(for: index) == answer ? "回答正确" : "回答错误")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(
                                vm.selection(for: index) == answer ? Color.green : Color.red
                            )
                    }
                    Text(question.explanation)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Button {
                        vm.submit(question: index)
                    } label: {
                        Text("提交").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.teal)
                    .disabled(vm.selection(for: index) == nil)
                }
            }
        }
    }
}

#Preview {
    WeaknessDrillView()
        .environmentObject(AppSettings())
        .modelContainer(for: QuestionRecord.self, inMemory: true)
}
