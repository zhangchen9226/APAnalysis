import XCTest
@testable import ExamMistakeAnalyzer

@MainActor
final class ReviewViewModelTests: XCTestCase {

    func testDueMasteredRecordReturnsButFutureRecordDoesNot() {
        let vm = ReviewViewModel(now: .fixture)
        XCTAssertEqual(
            vm.queue(from: [.dueMastered, .futureNeedsWork]).map(\.id),
            [QuestionRecord.dueMastered.id]
        )
    }

    func testMissingNextReviewDateSchedulesDeterministically() {
        let vm = ReviewViewModel(now: .fixture)
        let record = QuestionRecord()
        XCTAssertNil(record.nextReviewAt)
        XCTAssertEqual(
            vm.queue(from: [record]).map(\.id),
            [record.id]
        )
    }

    func testQueueSortsOverdueFirstThenByLapse() {
        let vm = ReviewViewModel(now: .fixture)
        let overdueLapses = QuestionRecord()
        overdueLapses.nextReviewAt = Calendar.beijingFixture
            .date(byAdding: .day, value: -1, to: .fixture)!
        overdueLapses.reviewLapseCount = 3
        let scheduled = QuestionRecord()
        scheduled.nextReviewAt = .fixture
        scheduled.reviewLapseCount = 1

        let queue = vm.queue(from: [scheduled, overdueLapses])
        XCTAssertEqual(queue.map(\.id), [overdueLapses.id, scheduled.id])
    }
}

// MARK: - 测试夹具

extension QuestionRecord {
    static var dueMastered: QuestionRecord {
        let record = QuestionRecord(masteryStatus: MasteryStatus.mastered.rawValue)
        record.nextReviewAt = .fixture
        return record
    }

    static var futureNeedsWork: QuestionRecord {
        let record = QuestionRecord(masteryStatus: MasteryStatus.needsWork.rawValue)
        record.nextReviewAt = Calendar.beijingFixture
            .date(byAdding: .day, value: 2, to: .fixture)!
        return record
    }
}
