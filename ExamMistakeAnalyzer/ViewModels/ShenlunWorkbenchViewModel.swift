import Foundation

/// 申论答题工作台状态机：提交自己的作答后才能请求 AI 辅助反馈。
@MainActor
final class ShenlunWorkbenchViewModel: ObservableObject {
    typealias GenerateFeedback = (String, [ShenlunCandidatePoint]) async throws -> ShenlunFeedbackV2

    @Published var taskRequirement = "" {
        didSet { invalidateSubmissionIfNeeded() }
    }
    @Published var answerDraft = "" {
        didSet { invalidateSubmissionIfNeeded() }
    }
    @Published var isSubmitted = false
    @Published var annotations: [ShenlunMaterialAnnotation] = []
    @Published var candidatePoints: [ShenlunCandidatePoint] = []
    @Published var draftVersions: [ShenlunDraftVersion] = []
    @Published var feedback: ShenlunFeedbackV2?
    @Published var isGeneratingFeedback = false
    @Published var errorMessage: String?
    private var isRestoring = false

    var canRequestFeedback: Bool {
        isSubmitted
            && !answerDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func markSubmitted() {
        guard !isSubmitted else { return }
        isSubmitted = true
        appendVersion()
    }

    func addAnnotation(_ annotation: ShenlunMaterialAnnotation) {
        annotations.append(annotation)
        invalidateSubmissionIfNeeded()
    }

    func addCandidatePoint(_ point: ShenlunCandidatePoint) {
        guard !candidatePoints.contains(where: { $0.text == point.text }) else { return }
        candidatePoints.append(point)
        invalidateSubmissionIfNeeded()
    }

    func toggleCandidatePoint(_ point: ShenlunCandidatePoint) {
        if let index = candidatePoints.firstIndex(where: { $0.text == point.text }) {
            candidatePoints.remove(at: index)
        } else {
            candidatePoints.append(point)
        }
        invalidateSubmissionIfNeeded()
    }

    func requestFeedback(using generate: GenerateFeedback) async {
        guard canRequestFeedback else {
            errorMessage = "请先提交自己的作答。"
            return
        }
        isGeneratingFeedback = true
        errorMessage = nil
        defer { isGeneratingFeedback = false }
        do {
            feedback = try await generate(answerDraft, candidatePoints)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func saveDraftVersion() {
        appendVersion()
    }

    func restore(from record: ShenlunPracticeRecord) {
        isRestoring = true
        defer { isRestoring = false }
        taskRequirement = record.taskRequirement
        answerDraft = record.answerDraft
        isSubmitted = record.isSubmitted
        annotations = record.annotations
        candidatePoints = record.candidatePoints
        draftVersions = record.drafts
        feedback = record.feedback
    }

    func persist(to record: ShenlunPracticeRecord) {
        record.taskRequirement = taskRequirement
        record.answerDraft = answerDraft
        record.isSubmitted = isSubmitted
        if isSubmitted, record.submittedAt == nil { record.submittedAt = .now }
        record.annotations = annotations
        record.candidatePoints = candidatePoints
        record.drafts = draftVersions
        record.feedback = feedback
        record.updatedAt = .now
    }

    private func appendVersion() {
        let trimmed = answerDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        draftVersions.append(ShenlunDraftVersion(
            id: UUID(),
            createdAt: .now,
            content: trimmed
        ))
    }

    private func invalidateSubmissionIfNeeded() {
        guard !isRestoring, isSubmitted else { return }
        isSubmitted = false
        feedback = nil
    }
}
