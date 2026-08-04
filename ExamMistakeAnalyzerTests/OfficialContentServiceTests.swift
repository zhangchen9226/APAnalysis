import XCTest
@testable import ExamMistakeAnalyzer

final class OfficialContentServiceTests: XCTestCase {

    private func record(
        id: String,
        kind: OfficialContentKind,
        facts: [String],
        checkedDate: String = "2026-08-01"
    ) -> OfficialContentRecord {
        OfficialContentRecord(
            id: id,
            kind: kind,
            officialPublisher: "（合成）权威发布",
            canonicalSourceURL: URL(string: "https://example.gov.cn/\(id)")!,
            publishedDate: "2026-07-01",
            effectiveDate: nil,
            checkedDate: checkedDate,
            jurisdiction: "全国",
            exam: "国考",
            schemaVersion: 1,
            version: "1",
            normalizedFacts: facts,
            expirationPolicy: "7 天复核"
        )
    }

    func testMissingSourceRejected() {
        var record = record(id: "r1", kind: .currentAffairs, facts: ["事实"])
        record.officialPublisher = ""
        let payload = OfficialContentPayload(schemaVersion: 1, records: [record])
        XCTAssertTrue(OfficialContentService.validate(payload).contains(.missingSource))
    }

    func testUnsupportedSchemaRejected() {
        let payload = OfficialContentPayload(schemaVersion: 99, records: [])
        XCTAssertTrue(
            OfficialContentService.validate(payload).contains(.unsupportedSchema(99))
        )
    }

    func testExpiredCalendarWarnsStale() {
        let calendar = record(id: "cal-1", kind: .examCalendar, facts: ["国考笔试 2026-11-29"])
        XCTAssertTrue(
            OfficialContentService.isStale(
                record: calendar,
                now: Calendar.beijingFixture.date(byAdding: .day, value: 30, to: .fixture)!
            )
        )
        XCTAssertFalse(
            OfficialContentService.isStale(record: calendar, now: .fixture)
        )
    }

    func testConflictingPositionRulesRejected() {
        let rule1 = record(id: "p1", kind: .positionRule, facts: ["学历=本科"])
        let rule2 = record(id: "p2", kind: .positionRule, facts: ["学历=硕士"])
        let payload = OfficialContentPayload(schemaVersion: 1, records: [rule1, rule2])
        XCTAssertTrue(
            OfficialContentService.validate(payload)
                .contains(.conflictingPositionRules("学历"))
        )
    }

    func testNetworkFailurePreservesCachedVerifiedData() async {
        let cached = OfficialContentPayload(
            schemaVersion: 1,
            records: [record(id: "r1", kind: .currentAffairs, facts: ["缓存事实"])]
        )
        var snapshot: OfficialContentSnapshot? = OfficialContentSnapshot(
            payload: cached,
            checkedAt: .fixture,
            lastError: nil
        )
        struct FetchFailure: Error {}
        let result = await OfficialContentService.readThrough(
            fetch: { throw FetchFailure() },
            cache: &snapshot
        )
        XCTAssertEqual(result.payload, cached)
        XCTAssertNotNil(result.lastError)
    }
}
