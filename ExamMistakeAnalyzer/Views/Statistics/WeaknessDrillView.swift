import SwiftUI
import SwiftData

@MainActor
final class WeaknessDrillViewModel: ObservableObject {
    @Published var practiceContent: String = ""
    @Published var questions: [PracticeQuestionV2] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    private var selections: [String: String] = [:]
    private var submittedIDs: Set<String> = []

    func generate(records: [QuestionRecord], settings: AppSettings) async {
        guard !records.isEmpty else {
            errorMessage = "没有错题数据，无法分析薄弱环节"
            return
        }
        let summary = buildWeaknessSummary(records)
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let service = settings.makeDeepSeekService()
            practiceContent = try await service.generatePracticeQuestions(weaknessSummary: summary)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 生成结构化练习题（一题一卡，答案提交前隐藏）。
    func generateV2(records: [QuestionRecord], settings: AppSettings) async {
        guard !records.isEmpty else {
            errorMessage = "没有错题数据，无法分析薄弱环节"
            return
        }
        let summary = buildWeaknessSummary(records)
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let service = settings.makeDeepSeekService()
            questions = try await service.generatePracticeQuestionsV2(weaknessSummary: summary)
            selections = [:]
            submittedIDs = []
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func selection(for question: PracticeQuestionV2) -> String? {
        selections[question.id]
    }

    func choose(option: String, for question: PracticeQuestionV2) {
        selections[question.id] = option
    }

    func submit(question: PracticeQuestionV2) {
        submittedIDs.insert(question.id)
    }

    func visibleAnswer(for question: PracticeQuestionV2) -> String? {
        submittedIDs.contains(question.id) ? question.correctAnswer : nil
    }

    // ponytail: reuses the same freq pattern as PeriodicReviewViewModel; extract if a third caller appears
    private func buildWeaknessSummary(_ records: [QuestionRecord]) -> String {
        func freq(_ items: [String]) -> [(String, Int)] {
            var d: [String: Int] = [:]
            for i in items where !i.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                d[i.trimmingCharacters(in: .whitespacesAndNewlines), default: 0] += 1
            }
            return d.sorted { $0.value > $1.value }
        }

        // 重点关注未掌握的题
        let weak = records.filter { $0.masteryEnum != .mastered }
        let source = weak.isEmpty ? records : weak

        var lines: [String] = []
        lines.append("【考生错题总数】\(records.count)，其中未掌握 \(weak.count) 题")
        lines.append("")

        let typeCounts = freq(source.map { $0.typeEnum.rawValue })
        lines.append("【薄弱题型分布】")
        for (type, count) in typeCounts { lines.append("  \(type)：\(count) 题") }
        lines.append("")

        let knowledges = freq(source.map(\.knowledgePoint))
        if !knowledges.isEmpty {
            lines.append("【高频薄弱知识点】（按出错次数排序）")
            for (name, count) in knowledges.prefix(8) { lines.append("  \(name)：\(count) 次") }
            lines.append("")
        }

        let errorTypes = freq(source.map(\.errorType))
        if !errorTypes.isEmpty {
            lines.append("【高频错误类型】")
            for (name, count) in errorTypes.prefix(5) { lines.append("  \(name)：\(count) 次") }
            lines.append("")
        }

        let bugs = freq(source.map(\.thinkingBug))
        if !bugs.isEmpty {
            lines.append("【高频思维漏洞】")
            for (name, count) in bugs.prefix(5) { lines.append("  \(name)：\(count) 次") }
            lines.append("")
        }

        // 给出几道典型错题的摘要，让 AI 理解考生的错法
        lines.append("【典型错题摘要】")
        for (i, r) in source.prefix(10).enumerated() {
            let stem = String((r.questionStem.isEmpty ? r.ocrRawText : r.questionStem).prefix(50))
                .replacingOccurrences(of: "\n", with: " ")
            lines.append("\(i+1). [\(r.typeEnum.rawValue)] \(stem)… 正确:\(r.correctAnswer) 我选:\(r.userAnswer) 错因:\(r.errorType)")
        }

        return lines.joined(separator: "\n")
    }
}

struct WeaknessDrillView: View {
    @Query private var records: [QuestionRecord]
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var vm = WeaknessDrillViewModel()

    var body: some View {
        NavigationStack {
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

                    if !vm.practiceContent.isEmpty {
                        practiceCard
                    }
                    if !vm.questions.isEmpty {
                        questionsCard
                    }
                }
                .padding()
            }
            .background(Color.platformGroupedBackground)
            .navigationTitle("薄弱专项训练")
            .inlineNavigationTitle()
        }
    }

    private var infoCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 8) {
                Label("智能出题", systemImage: "brain.head.profile")
                    .font(.headline).foregroundStyle(.teal)
                let weakCount = records.filter { $0.masteryEnum != .mastered }.count
                Text("根据你的 \(weakCount) 道未掌握错题，AI 会分析你的薄弱知识点，针对性出 5 道模拟练习题。")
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
            ForEach(vm.questions) { question in
                let index = vm.questions.firstIndex { $0.id == question.id } ?? 0
                questionCard(question, index: index)
            }
        }
    }

    private func questionCard(_ question: PracticeQuestionV2, index: Int) -> some View {
        CardContainer {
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
                        vm.choose(option: option, for: question)
                    } label: {
                        HStack {
                            Text(option).font(.callout)
                            Spacer()
                            if vm.selection(for: question) == option {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.blue)
                            }
                        }
                        .padding(10)
                        .background(
                            vm.selection(for: question) == option
                                ? Color.blue.opacity(0.15)
                                : Color.platformTertiaryFill
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }

                if let answer = vm.visibleAnswer(for: question) {
                    HStack {
                        Text("正确答案：\(answer)")
                            .font(.callout.weight(.semibold))
                        Spacer()
                        Text(vm.selection(for: question) == answer ? "回答正确" : "回答错误")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(
                                vm.selection(for: question) == answer ? Color.green : Color.red
                            )
                    }
                    Text(question.explanation)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Button {
                        vm.submit(question: question)
                    } label: {
                        Text("提交").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.teal)
                    .disabled(vm.selection(for: question) == nil)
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
