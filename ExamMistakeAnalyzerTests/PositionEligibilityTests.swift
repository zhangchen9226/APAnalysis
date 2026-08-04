import XCTest
@testable import ExamMistakeAnalyzer

final class PositionEligibilityTests: XCTestCase {

    private func rule(id: String, facts: [String]) -> OfficialContentRecord {
        OfficialContentRecord(
            id: id,
            kind: .positionRule,
            officialPublisher: "（合成）招考单位",
            canonicalSourceURL: URL(string: "https://example.gov.cn/\(id)")!,
            publishedDate: "2026-07-01",
            effectiveDate: nil,
            checkedDate: "2026-08-01",
            jurisdiction: "全国",
            exam: "国考",
            schemaVersion: 1,
            version: "1",
            normalizedFacts: facts,
            expirationPolicy: "公告为准"
        )
    }

    func testNoDefinitiveConclusionWithoutOfficialAnnouncement() {
        let result = PositionEligibilityMatcher.match(
            userFacts: ["学历": "本科"],
            rules: [rule(id: "p1", facts: ["学历=本科"])]
        )
        XCTAssertFalse(result.hasDefinitiveConclusion)
    }

    func testMatchStatusesClassifyCorrectly() {
        let result = PositionEligibilityMatcher.match(
            userFacts: ["学历": "本科"],
            rules: [rule(id: "p1", facts: ["学历=本科", "年龄<35", "专业=法学"])]
        )
        let statuses = Dictionary(
            uniqueKeysWithValues: result.matches.map { ($0.condition, $0.status) }
        )
        XCTAssertEqual(statuses["学历=本科"], .matched)
        XCTAssertEqual(statuses["年龄<35"], .uncertain)
        XCTAssertEqual(statuses["专业=法学"], .uncertain)
    }

    func testFailedConditionIsMarked() {
        let result = PositionEligibilityMatcher.match(
            userFacts: ["学历": "大专"],
            rules: [rule(id: "p1", facts: ["学历=本科"])]
        )
        XCTAssertEqual(result.matches.first?.status, .failed)
    }
}
