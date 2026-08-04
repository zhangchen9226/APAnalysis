import XCTest
@testable import ExamMistakeAnalyzer

final class ShenlunAnalysisContractTests: XCTestCase {

    func testUnknownRoleFallsBackToOtherWithoutLosingItem() throws {
        let payload = try JSONDecoder().decode(
            ShenlunArticleAnalysisPayload.self,
            from: Data(#"{"schemaVersion":2,"items":[{"role":"future_role"}]}"#.utf8)
        )
        XCTAssertEqual(payload.items.count, 1)
        XCTAssertEqual(payload.items.first?.role, .other)
    }

    func testUnknownCategoryAndPositionFallBack() throws {
        let payload = try JSONDecoder().decode(
            ShenlunArticleAnalysisPayload.self,
            from: Data(#"{"schemaVersion":2,"items":[{"category":"new_kind","position":"unknown"}]}"#.utf8)
        )
        XCTAssertEqual(payload.items.first?.category, .other)
        XCTAssertEqual(payload.items.first?.position, .general)
    }

    func testUnknownSchemaVersionRejected() {
        XCTAssertThrowsError(try JSONDecoder().decode(
            ShenlunArticleAnalysisPayload.self,
            from: Data(#"{"schemaVersion":3,"items":[]}"#.utf8)
        ))
    }

    func testFullDraftRoundTrips() throws {
        let draft = ShenlunMaterialDraft(
            title: "基层治理",
            text: "推进基层治理需要精准回应群众需求。",
            category: .countermeasure,
            themeIDs: ["grassroots"],
            role: .countermeasure,
            position: .argument,
            usageInstruction: "用于对策段分论点",
            sourceExcerpt: "推进基层治理需要精准回应群众需求",
            paragraphIndex: 2,
            semanticKey: "grassroots:countermeasure:需求导向",
            priority: 1
        )
        let payload = ShenlunArticleAnalysisPayload(
            articleURL: "https://example.org/article/1",
            thesis: "基层治理重在精准",
            themes: [ShenlunTheme(id: "grassroots", name: "基层治理")],
            items: [draft]
        )
        let data = try JSONEncoder().encode(payload)
        let decoded = try JSONDecoder().decode(ShenlunArticleAnalysisPayload.self, from: data)
        XCTAssertEqual(decoded, payload)
        XCTAssertEqual(decoded.schemaVersion, 2)
    }
}
