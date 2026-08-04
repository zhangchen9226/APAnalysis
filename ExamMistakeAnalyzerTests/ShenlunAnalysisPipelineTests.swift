import XCTest
@testable import ExamMistakeAnalyzer

final class ShenlunAnalysisPipelineTests: XCTestCase {

    private func article() -> OpinionArticle {
        OpinionArticle.fixture(paragraphs: [
            "推进基层治理需要精准回应群众需求，才能让公共服务更加有效。",
            "数字技术正在重塑社会治理的基本逻辑。",
            "公共服务供给要更加精准有效。",
            "青年人才下沉基层需要政策保障。"
        ])
    }

    private func validItem(
        excerpt: String = "推进基层治理需要精准回应群众需求",
        paragraph: Int = 0,
        category: ShenlunMaterialCategory = .countermeasure
    ) -> ShenlunMaterialDraft {
        ShenlunMaterialDraft(
            title: "基层治理",
            text: excerpt,
            category: category,
            themeIDs: ["grassroots"],
            role: .countermeasure,
            position: .argument,
            usageInstruction: "对策段",
            sourceExcerpt: excerpt,
            paragraphIndex: paragraph,
            semanticKey: "grassroots:countermeasure:需求导向",
            priority: 1
        )
    }

    func testAllValidItemsAccepted() async {
        let pipeline = ShenlunAnalysisPipeline { article, _ in
            ShenlunArticleAnalysisPayload(
                articleURL: article.url,
                thesis: "基层治理重在精准",
                themes: [],
                items: [self.validItem()]
            )
        }
        let outcome = await pipeline.analyze(article())
        XCTAssertEqual(outcome.acceptedCount, 1)
        XCTAssertTrue(outcome.isFullySuccessful)
        XCTAssertEqual(outcome.rejectedCounts, [:])
    }

    func testInventedExcerptRejected() async {
        let pipeline = ShenlunAnalysisPipeline { article, _ in
            ShenlunArticleAnalysisPayload(
                articleURL: article.url,
                thesis: "",
                themes: [],
                items: [self.validItem(excerpt: "原文从未出现的规范表述")]
            )
        }
        let outcome = await pipeline.analyze(article())
        XCTAssertEqual(outcome.acceptedCount, 0)
        XCTAssertEqual(outcome.rejectedCounts[.inventedExcerpt], 1)
        XCTAssertFalse(outcome.isFullySuccessful)
    }

    func testWrongURLRejectsAllItems() async {
        let pipeline = ShenlunAnalysisPipeline { _, _ in
            ShenlunArticleAnalysisPayload(
                articleURL: "https://other.example/x",
                thesis: "",
                themes: [],
                items: [self.validItem()]
            )
        }
        let outcome = await pipeline.analyze(article())
        XCTAssertEqual(outcome.rejectedCounts[.invalidURL], 1)
        XCTAssertFalse(outcome.isFullySuccessful)
    }

    func testOverlongTextRejected() async {
        let pipeline = ShenlunAnalysisPipeline { article, _ in
            var item = self.validItem()
            item.text = String(repeating: "长", count: 101)
            return ShenlunArticleAnalysisPayload(
                articleURL: article.url,
                thesis: "",
                themes: [],
                items: [item]
            )
        }
        let outcome = await pipeline.analyze(article())
        XCTAssertEqual(outcome.rejectedCounts[.overlongText], 1)
        XCTAssertEqual(outcome.acceptedCount, 0)
    }

    func testExcessCountermeasuresCapped() async {
        let excerpts = [
            "推进基层治理需要精准回应群众需求",
            "数字技术正在重塑社会治理的基本逻辑",
            "公共服务供给要更加精准有效",
            "青年人才下沉基层需要政策保障"
        ]
        let pipeline = ShenlunAnalysisPipeline { article, _ in
            ShenlunArticleAnalysisPayload(
                articleURL: article.url,
                thesis: "",
                themes: [],
                items: excerpts.enumerated().map { index, excerpt in
                    self.validItem(excerpt: excerpt, paragraph: index)
                }
            )
        }
        let outcome = await pipeline.analyze(article())
        XCTAssertEqual(outcome.acceptedCount, 3)
        XCTAssertEqual(outcome.rejectedCounts[.overLimit], 1)
    }

    func testTransportFailureYieldsUnknownSchemaRejection() async {
        struct TestFailure: Error {}
        let pipeline = ShenlunAnalysisPipeline { _, _ in
            throw TestFailure()
        }
        let outcome = await pipeline.analyze(article())
        XCTAssertNil(outcome.payload)
        XCTAssertEqual(outcome.rejectedCounts[.unknownSchema], 1)
        XCTAssertFalse(outcome.isFullySuccessful)
    }
}

// MARK: - 测试夹具

extension OpinionArticle {
    static func fixture(
        paragraphs: [String],
        url: String = "https://example.org/article/1"
    ) -> OpinionArticle {
        OpinionArticle(
            title: "合成标题",
            date: "2026-08-01",
            url: url,
            content: paragraphs.joined(separator: "\n"),
            paragraphs: paragraphs
        )
    }
}
