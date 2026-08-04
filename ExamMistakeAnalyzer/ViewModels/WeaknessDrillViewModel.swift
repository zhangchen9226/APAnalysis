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
    private var sessionStartedAt: Date?

    func generate(records: [QuestionRecord], settings: AppSettings) async {
        guard !records.isEmpty else {
            errorMessage = "没有错题数据，无法分析薄弱环节"
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            practiceContent = try await settings.makeDeepSeekService()
                .generatePracticeQuestions(weaknessSummary: buildWeaknessSummary(records))
            sessionStartedAt = .now
            questions = []
            sessionResult = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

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
            sessionStartedAt = .now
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

    func isCorrect(question index: Int) -> Bool {
        guard questions.indices.contains(index),
              let selection = selection(for: index) else { return false }
        return Self.optionLabel(selection) == Self.optionLabel(questions[index].correctAnswer)
    }

    func finishSession(now: Date = .now) {
        let correct = questions.indices.filter {
            submittedIDs.contains(questions[$0].id) && isCorrect(question: $0)
        }.count
        sessionResult = PracticeSessionResult(
            attemptedCount: questions.count,
            correctCount: correct,
            durationSeconds: sessionStartedAt.map { max(0, Int(now.timeIntervalSince($0))) } ?? 0,
            targetErrorCodes: Array(Set(questions.map(\.targetErrorCode))),
            sourceType: questions.isEmpty ? "none" : "generated"
        )
    }

    func recordFinishedSession(
        eventStore: StudyEventStore,
        now: Date = .now,
        calendar: Calendar = .beijingFixture
    ) throws {
        finishSession(now: now)
        guard let sessionResult else { return }
        try eventStore.record(StudyEventRecord(
            kind: .practice,
            occurredAt: now,
            module: "weakness",
            sourceID: UUID().uuidString,
            planTaskKey: "\(DailyPlanBuilder.dateKey(for: now, calendar: calendar))-weakness",
            attemptedCount: sessionResult.attemptedCount,
            correctCount: sessionResult.correctCount,
            durationSeconds: sessionResult.durationSeconds,
            outcome: "completed",
            metadata: ["sourceType": sessionResult.sourceType]
        ))
    }

    private static func optionLabel(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard let first = trimmed.first, first >= "A", first <= "Z" else { return trimmed }
        return String(first)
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
