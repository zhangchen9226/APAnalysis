import XCTest
import SwiftData
@testable import ExamMistakeAnalyzer

@MainActor
final class ExamPaperReviewTests: XCTestCase {

    func testCorrectCannotExceedQuestions() {
        let review = ExamPaperReview(
            moduleEntries: [.init(module: .yuyan, questionCount: 5, correctCount: 6, timeMinutes: 10)],
            totalTimeMinutes: 10
        )
        XCTAssertTrue(
            ExamPaperReviewAnalyzer.validate(review)
                .contains(.correctExceedsQuestions(QuestionType.yuyan.rawValue))
        )
    }

    func testNegativeTimeRejected() {
        let review = ExamPaperReview(
            moduleEntries: [.init(module: .yuyan, questionCount: 5, correctCount: 4, timeMinutes: -1)],
            totalTimeMinutes: -1
        )
        XCTAssertTrue(ExamPaperReviewAnalyzer.validate(review).contains(.negativeTime))
    }

    func testModuleTotalsEqualPaperTotalsExactly() {
        let review = ExamPaperReview(
            moduleEntries: [
                .init(module: .yuyan, questionCount: 40, correctCount: 30, timeMinutes: 40),
                .init(module: .panduan, questionCount: 40, correctCount: 32, timeMinutes: 35),
            ],
            totalTimeMinutes: 75
        )
        let analysis = ExamPaperReviewAnalyzer.analyze(review)
        XCTAssertEqual(analysis.totalQuestions, 80)
        XCTAssertEqual(analysis.totalCorrect, 62)
        XCTAssertEqual(analysis.accuracy, 62.0 / 80.0)
        XCTAssertEqual(analysis.secondsPerQuestion, 75.0 * 60.0 / 80.0)
        XCTAssertTrue(ExamPaperReviewAnalyzer.validate(review).isEmpty)
    }

    func testModuleTotalsMismatchDetected() {
        let review = ExamPaperReview(
            moduleEntries: [.init(module: .yuyan, questionCount: 40, correctCount: 30, timeMinutes: 40)],
            totalTimeMinutes: 99
        )
        XCTAssertTrue(ExamPaperReviewAnalyzer.validate(review).contains(.moduleTotalsMismatch))
    }

    func testCauseCountsCannotExceedIncorrect() {
        let review = ExamPaperReview(
            moduleEntries: [.init(module: .yuyan, questionCount: 10, correctCount: 8, timeMinutes: 10)],
            totalTimeMinutes: 10,
            carelessCount: 5
        )
        XCTAssertTrue(
            ExamPaperReviewAnalyzer.validate(review).contains(.causeCountExceedsIncorrect)
        )
    }

    func testEmptyPaperCannotBeComplete() {
        let review = ExamPaperReview()
        XCTAssertTrue(
            ExamPaperReviewAnalyzer.validate(review).contains(.emptyPaperCannotBeComplete)
        )
    }

    func testSaveProducesPaperReviewEvent() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(
            for: [ExamPaperReview.self, StudyEventRecord.self],
            configurations: config
        )
        let context = ModelContext(container)
        let store = StudyEventStore(context: context)

        let vm = ExamPaperReviewViewModel()
        vm.paperName = "2026 国考模拟"
        vm.totalTimeMinutes = 25
        vm.moduleEntries = [.init(module: .ziliao, questionCount: 20, correctCount: 15, timeMinutes: 25)]
        try vm.save(into: context, eventStore: store)

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ExamPaperReview>()), 1)
        let events = try store.events(since: .distantPast)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.kind, .paperReview)
        XCTAssertEqual(events.first?.attemptedCount, 20)
        XCTAssertEqual(events.first?.correctCount, 15)
    }
}
