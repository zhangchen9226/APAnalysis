import XCTest
import SwiftData
@testable import ExamMistakeAnalyzer

@MainActor
final class ShenlunRepositoryTests: XCTestCase {

    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(
            for: [
                QuestionRecord.self,
                ShenlunArticleAnalysisRecord.self,
                ShenlunMaterialRecord.self
            ],
            configurations: config
        )
    }

    private func article() -> OpinionArticle {
        OpinionArticle.fixture(paragraphs: [
            "推进基层治理需要精准回应群众需求，才能让公共服务更加有效。",
            "数字技术正在重塑社会治理的基本逻辑。"
        ])
    }

    private func validItem() -> ShenlunMaterialDraft {
        ShenlunMaterialDraft(
            title: "基层治理",
            text: "推进基层治理需要精准回应群众需求",
            category: .countermeasure,
            themeIDs: ["grassroots"],
            role: .countermeasure,
            position: .argument,
            usageInstruction: "对策段",
            sourceExcerpt: "推进基层治理需要精准回应群众需求",
            paragraphIndex: 0,
            semanticKey: "grassroots:countermeasure:需求导向",
            priority: 1
        )
    }

    private func outcome(
        items: [ShenlunMaterialDraft],
        fingerprint: String? = nil
    ) -> ShenlunArticleAnalysisOutcome {
        let payload = ShenlunArticleAnalysisPayload(
            articleURL: article().url,
            thesis: "基层治理重在精准",
            themes: [],
            items: items
        )
        return ShenlunArticleAnalysisOutcome(
            payload: payload,
            acceptedCount: items.count,
            rejectedCounts: [:],
            isFullySuccessful: true,
            fingerprint: fingerprint ?? ShenlunContextSelector.context(for: article()).fingerprint
        )
    }

    func testIdempotentRerunAddsNoRecords() throws {
        let repository = ShenlunMaterialRepository(context: ModelContext(try makeContainer()))
        let item = validItem()
        try repository.apply(outcome: outcome(items: [item]), article: article())
        let countAfterFirst = try repository.materialRecords().count

        try repository.apply(outcome: outcome(items: [item]), article: article())
        XCTAssertEqual(try repository.materialRecords().count, countAfterFirst)
        XCTAssertEqual(countAfterFirst, 1)
    }

    func testChangedBodyPermitsReanalysis() throws {
        let repository = ShenlunMaterialRepository(context: ModelContext(try makeContainer()))
        try repository.apply(outcome: outcome(items: [validItem()]), article: article())
        try repository.apply(
            outcome: outcome(items: [validItem()], fingerprint: "new-fingerprint"),
            article: article()
        )
        let record = try XCTUnwrap(repository.articleRecord(for: article().url))
        XCTAssertEqual(record.bodyFingerprint, "new-fingerprint")
        XCTAssertEqual(record.stateRaw, ShenlunArticleState.succeeded.rawValue)
    }

    func testFailedReanalysisRetainsOldRecords() throws {
        let repository = ShenlunMaterialRepository(context: ModelContext(try makeContainer()))
        try repository.apply(outcome: outcome(items: [validItem()]), article: article())
        let countBefore = try repository.materialRecords().count

        let failed = ShenlunArticleAnalysisOutcome(
            payload: nil,
            acceptedCount: 0,
            rejectedCounts: [.unknownSchema: 1],
            isFullySuccessful: false,
            fingerprint: "changed"
        )
        try repository.apply(outcome: failed, article: article())
        XCTAssertEqual(try repository.materialRecords().count, countBefore)
    }

    func testMatchingSemanticGroupInheritsFeaturedState() throws {
        let repository = ShenlunMaterialRepository(context: ModelContext(try makeContainer()))
        try repository.apply(outcome: outcome(items: [validItem()]), article: article())
        let groupKey = try XCTUnwrap(repository.materialRecords().first?.groupKey)
        try repository.setFeatured(groupKey: groupKey, featured: true)

        // 换指纹触发重写，精选状态应继承
        try repository.apply(
            outcome: outcome(items: [validItem()], fingerprint: "rewritten"),
            article: article()
        )
        XCTAssertTrue(try repository.materialRecords().allSatisfy(\.isFeatured))
    }

    func testGroupedSourcesPersistPerGroup() throws {
        let repository = ShenlunMaterialRepository(context: ModelContext(try makeContainer()))
        let materials = Array<ShenlunMaterialDraft>.twoSourceParaphrase
        try repository.apply(outcome: outcome(items: materials), article: article())
        let records = try repository.materialRecords()
        XCTAssertEqual(records.count, 2)
        XCTAssertEqual(Set(records.map(\.groupKey)).count, 1)
    }
}
