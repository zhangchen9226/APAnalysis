import XCTest
import SwiftData
@testable import ExamMistakeAnalyzer

@MainActor
final class StudyCardStoreTests: XCTestCase {

    func testBundledCatalogIsValid() {
        let cards = StudyCardStore.loadBundled()
        XCTAssertFalse(cards.isEmpty)
        XCTAssertTrue(StudyCardStore.isValid(cards))
    }

    func testDuplicateIDsFailValidation() {
        var cards = StudyCardStore.loadBundled()
        cards.append(cards[0])
        XCTAssertTrue(StudyCardStore.validate(cards).contains(.duplicateIDs))
    }

    func testEmptyContentFailsValidation() {
        var cards = StudyCardStore.loadBundled()
        cards[0].back = ""
        XCTAssertTrue(StudyCardStore.validate(cards).contains(.emptyContent(cards[0].id)))
    }

    func testUnsupportedVersionFailsValidation() {
        var cards = StudyCardStore.loadBundled()
        cards[0].version = "99"
        XCTAssertTrue(StudyCardStore.validate(cards).contains(.unsupportedVersion(cards[0].id)))
    }

    func testAnswerHiddenUntilFlipAndConfidenceCreatesEvent() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: [StudyEventRecord.self], configurations: config)
        let store = StudyEventStore(context: ModelContext(container))

        let vm = StudyCardReviewViewModel()
        let card = try XCTUnwrap(StudyCardStore.loadBundled().first)
        vm.start(cards: [card])

        XCTAssertFalse(vm.isFlipped)
        vm.flip()
        XCTAssertTrue(vm.isFlipped)

        try vm.respond(confidence: .recall, eventStore: store, now: .fixture)
        XCTAssertEqual(try store.events(since: .distantPast).count, 1)
        XCTAssertNotNil(vm.nextReviewDates[card.id])
        XCTAssertEqual(
            vm.nextReviewDates[card.id],
            Calendar.beijingFixture.date(byAdding: .day, value: 3, to: .fixture)
        )
    }
}
