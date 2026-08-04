import Foundation

/// 能力画像展示状态。
@MainActor
final class AbilityProfileViewModel: ObservableObject {
    @Published var profile: AbilityProfile?

    func refresh(
        questions: [QuestionRecord],
        events: [StudyEventRecord],
        papers: [ExamPaperReview]
    ) {
        profile = AbilityProfileCalculator().compute(
            questions: questions,
            events: events,
            papers: papers
        )
    }
}
