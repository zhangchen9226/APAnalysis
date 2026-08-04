import XCTest
import SwiftData
@testable import ExamMistakeAnalyzer

@MainActor
final class StudyEventPersistenceTests: XCTestCase {

    func testEventRoundTripAndQuery() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: [StudyEventRecord.self], configurations: config)
        let store = StudyEventStore(context: ModelContext(container))

        let event = StudyEventRecord(
            kind: .practice,
            occurredAt: .fixture,
            module: "资料分析",
            sourceID: "q-1",
            attemptedCount: 5,
            correctCount: 4,
            outcome: "mastered",
            metadata: ["target": "读数"]
        )
        try store.record(event)

        let since = Calendar.beijingFixture.date(byAdding: .day, value: -1, to: .fixture)!
        let events = try store.events(since: since)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].kind, .practice)
        XCTAssertEqual(events[0].metadata["target"], "读数")

        XCTAssertEqual(try store.events(for: "q-1").count, 1)
        XCTAssertEqual(try store.events(for: "missing").count, 0)
    }

    func testStudyEventDTOExportsWithoutQuestionBodies() throws {
        let event = StudyEventRecord(
            kind: .review,
            module: "言语理解",
            sourceID: "uuid-1",
            metadata: ["planTask": "task-1"]
        )
        let data = try ExportImportService.exportStudyEvents([event])
        let json = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(json.contains("题干"))

        let dtos = try JSONDecoder().decode([StudyEventDTO].self, from: data)
        XCTAssertEqual(dtos.first?.kindRaw, StudyEventKind.review.rawValue)
        XCTAssertEqual(dtos.first?.metadata["planTask"], "task-1")
        XCTAssertEqual(dtos.first?.toModel().module, "言语理解")
    }
}
