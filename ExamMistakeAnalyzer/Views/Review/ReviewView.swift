import SwiftUI
import SwiftData

struct ReviewView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var composition: AppComposition
    @Environment(\.appTheme) private var theme
    @Query private var records: [QuestionRecord]
    @StateObject private var vm = ReviewViewModel()

    @State private var started = false
    private let answerOptions = ["A", "B", "C", "D", "E"]
    private var storage: StorageService { StorageService(context: modelContext) }
    private var eventStore: StudyEventStore { StudyEventStore(context: modelContext) }

    var body: some View {
        Group {
            if !started {
                startScreen
            } else if vm.finished {
                finishScreen
            } else if let record = vm.current {
                reviewScreen(record)
            }
        }
        .background(theme.background)
        .navigationTitle("复盘训练")
        .inlineNavigationTitle()
        .toolbar {
            if started && !vm.finished {
                ToolbarItem(placement: .cancellationAction) {
                    Button("结束") { started = false }
                }
                ToolbarItem(placement: .primaryAction) {
                    Text(vm.progressText).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - 开始页
    private var startScreen: some View {
        VStack(spacing: 20) {
            let pool = vm.queue(from: records)
            Image(systemName: "arrow.triangle.2.circlepath.circle")
                .font(.system(size: 64)).foregroundStyle(.orange)
            Text("待复盘 / 待强化：\(pool.count) 题")
                .font(.headline)
            Text("按到期时间与遗忘风险排序，重新作答后再揭晓答案与 AI 分析。")
                .font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).padding(.horizontal, 32)

            Button {
                vm.start(from: records)
                started = true
            } label: {
                Label("开始复盘", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal, 40)
            .disabled(pool.isEmpty)

            if let error = vm.errorMessage {
                Text(error).font(.callout).foregroundStyle(.red)
            }

            if pool.isEmpty {
                Text("当前没有需要复盘的错题 🎉").font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding()
    }

    // MARK: - 复盘做题页
    private func reviewScreen(_ record: QuestionRecord) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                CardContainer {
                    VStack(alignment: .leading, spacing: 12) {
                        TypeBadge(type: record.typeEnum)
                        Text(record.questionStem.isEmpty ? record.ocrRawText : record.questionStem)
                            .font(.body).fixedSize(horizontal: false, vertical: true)
                        ForEach(record.options, id: \.label) { option in
                            HStack(alignment: .top, spacing: 8) {
                                Text(option.label).font(.subheadline.weight(.bold)).frame(width: 20, alignment: .leading)
                                Text(option.text).font(.callout)
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("选择你的答案").font(.subheadline.weight(.semibold))
                    AnswerOptionPicker(
                        options: Array(answerOptions.prefix(record.options.count)),
                        selection: $vm.selectedAnswer
                    )
                }

                if !vm.hasSubmitted {
                    Button {
                        vm.submit()
                    } label: {
                        Text("提交答案").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(vm.selectedAnswer.isEmpty)
                } else {
                    resultSection(record)
                }
            }
            .padding()
        }
    }

    private func resultSection(_ record: QuestionRecord) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            CardContainer {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: vm.isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(vm.isCorrect ? .green : .red)
                        Text(vm.isCorrect ? "回答正确" : "回答错误").font(.headline)
                    }
                    HStack(spacing: 24) {
                        AnswerBadge(label: "正确答案", value: record.correctAnswer, isCorrect: true)
                        AnswerBadge(label: "本次选择", value: vm.selectedAnswer, isCorrect: vm.isCorrect)
                        AnswerBadge(label: "原错误", value: record.userAnswer, isCorrect: false)
                    }
                }
            }

            if composition.analysisMode == .v2, let v2 = record.analysisV2 {
                CardContainer {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("AI 分析", systemImage: "sparkles")
                            .font(.headline)
                            .foregroundStyle(.purple)
                        AnalysisSummaryCard(analysis: v2)
                    }
                }
            } else if record.hasAIAnalysis {
                CardContainer {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("AI 分析", systemImage: "sparkles").font(.headline).foregroundStyle(.purple)
                        InfoBlock(title: "思维漏洞", systemImage: "brain.head.profile", content: record.thinkingBug, tint: .orange)
                        InfoBlock(title: "我的答案为什么错", systemImage: "xmark.circle", content: record.whyUserAnswerIsWrong, tint: .red)
                        InfoBlock(title: "类似陷阱提醒", systemImage: "exclamationmark.shield", content: record.similarTrap, tint: .pink)
                        if !record.hasStructuredText {
                            Text(record.aiAnalysis).font(.callout)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("本次掌握情况").font(.subheadline.weight(.semibold))
                HStack(spacing: 10) {
                    outcomeButton("仍然不会", .stillConfused, .red, record)
                    outcomeButton("有点理解", .partial, .orange, record)
                    outcomeButton("已掌握", .mastered, .green, record)
                }
                if let error = vm.errorMessage {
                    Text(error)
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            }
        }
    }

    private func outcomeButton(_ title: String, _ outcome: AdaptiveReviewOutcome,
                               _ color: Color, _ record: QuestionRecord) -> some View {
        Button {
            vm.record(outcome: outcome, storage: storage, eventStore: eventStore)
        } label: {
            Text(title).font(.caption.weight(.medium))
                .frame(maxWidth: .infinity).padding(.vertical, 12)
                .background(color.opacity(0.15)).foregroundStyle(color)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 完成页
    private var finishScreen: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 64)).foregroundStyle(.green)
            Text("本轮复盘完成！").font(.title2.weight(.bold))
            Text("已复盘 \(vm.queue.count) 题，状态已更新。").foregroundStyle(.secondary)
            Button("返回") { started = false }
                .buttonStyle(.borderedProminent).controlSize(.large)
        }
        .padding()
    }
}

private extension QuestionRecord {
    var hasStructuredText: Bool {
        !thinkingBug.isEmpty || !whyUserAnswerIsWrong.isEmpty || !errorType.isEmpty
    }
}

#Preview {
    ReviewView()
        .modelContainer(for: QuestionRecord.self, inMemory: true)
}
