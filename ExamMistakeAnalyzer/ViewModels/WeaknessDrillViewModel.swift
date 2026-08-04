import Foundation

/// 薄弱专项训练状态机：一题一卡，答案提交前隐藏；完成后产出会话结果。
@MainActor
final class WeaknessDrillViewModel: ObservableObject {
    @Published var practiceContent: String = ""
    @Published var questions: [PracticeQuestionV2] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published private(set) var selections: [String: String] = [:]
    @Published private(set) var submittedIDs: Set<String> = []
    @Published var sessionResult: PracticeSessionResult?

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
            sessionResult = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func selection(for index: Int) -> String? {
        guard questions.indices.contains(index) else { return nil }
        return selections[questions[index].id]
    }

    func choose(option: String, for index: Int) {
        guard questions.indices.contains(index) else { return }
        selections[questions[index].id] = option
    }

    func submit(question index: Int) {
        guard questions.indices.contains(index) else { return }
        submittedIDs.insert(questions[index].id)
    }

    func visibleAnswer(for index: Int) -> String? {
        guard questions.indices.contains(index) else { return nil }
        let question = questions[index]
        return submittedIDs.contains(question.id) ? question.correctAnswer : nil
    }

    func finishSession() {
        let correct = questions.filter {
            submittedIDs.contains($0.id) && selections[$0.id] == $0.correctAnswer
        }.count
        sessionResult = PracticeSessionResult(
            attemptedCount: questions.count,
            correctCount: correct,
            durationSeconds: 0,
            targetErrorCodes: Array(Set(questions.map(\.targetErrorCode))),
            sourceType: questions.isEmpty ? "none" : "generated"
        )
    }

    private func buildWeaknessSummary(_ records: [QuestionRecord]) -> String {
        func freq(_ items: [String]) -> [(String, Int)] {
            var d: [String: Int] = [:]
            for item in items where !item.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                d[item.trimmingCharacters(in: .whitespacesAndNewlines), default: 0] += 1
            }
            return d.sorted { $0.value > $1.value }
        }
        let weak = records.filter { $0.masteryEnum != .mastered }
        let source = weak.isEmpty ? records : weak
        var lines: [String] = []
        lines.append("【考生错题总数】\(records.count)，其中未掌握 \(weak.count) 题")
        lines.append("")
        for (name, count) in freq(source.map { $0.typeEnum.rawValue }).prefix(5) {
            lines.append("\(name)：\(count) 次")
        }
        lines.append("")
        for (name, count) in freq(source.map(\.knowledgePoint)).prefix(8) {
            lines.append("\(name)：\(count) 次")
        }
        lines.append("")
        for (name, count) in freq(source.map(\.errorType)).prefix(5) {
            lines.append("\(name)：\(count) 次")
        }
        return lines.joined(separator: "\n")
    }
}
