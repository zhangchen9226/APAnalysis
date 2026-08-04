import XCTest
@testable import ExamMistakeAnalyzer

final class ShenlunQuoteLocatorTests: XCTestCase {

    func testLocatorFallsBackFromWrongParagraphHintToWholeArticle() {
        let paragraphs = ["第一段", "推进基层治理需要精准回应群众需求。", "第三段"]
        let result = ShenlunQuoteLocator.locate(
            excerpt: "精准回应群众需求",
            hintedParagraphIndex: 0,
            in: paragraphs
        )
        XCTAssertEqual(result?.paragraphIndex, 1)
    }

    func testInventedExcerptIsRejected() {
        XCTAssertNil(ShenlunQuoteLocator.locate(
            excerpt: "原文从未出现的规范表述",
            hintedParagraphIndex: 1,
            in: ["真实原文"]
        ))
    }

    func testRepeatedQuotePrefersHintedParagraph() {
        let paragraphs = ["第一段也有精准回应群众需求。", "第二段再谈精准回应群众需求。"]
        let result = ShenlunQuoteLocator.locate(
            excerpt: "精准回应群众需求",
            hintedParagraphIndex: 1,
            in: paragraphs
        )
        XCTAssertEqual(result?.paragraphIndex, 1)
        XCTAssertTrue(result?.isAmbiguous == true)
    }

    func testAmbiguousQuoteWithoutHintReturnsEarliest() {
        let paragraphs = ["甲处有需求导向内容。", "乙处也有需求导向内容。"]
        let result = ShenlunQuoteLocator.locate(
            excerpt: "需求导向内容",
            hintedParagraphIndex: nil,
            in: paragraphs
        )
        XCTAssertEqual(result?.paragraphIndex, 0)
        XCTAssertTrue(result?.isAmbiguous == true)
    }

    func testUTF16OffsetsWithEmoji() {
        let paragraph = "推进基层治理🚀需要精准回应群众需求。"
        let result = ShenlunQuoteLocator.locate(
            excerpt: "精准回应群众需求",
            hintedParagraphIndex: 0,
            in: [paragraph]
        )
        XCTAssertEqual(result?.paragraphIndex, 0)
        // 9 个汉字前有一个 emoji（2 个 UTF-16 单元）：location == 10
        XCTAssertEqual(result?.range.location, 10)
        XCTAssertEqual(result?.range.length, 8)
    }

    func testLineEndingNormalizationPreservesMatch() {
        let paragraphs = ["第一行\r\n推进基层治理需要精准回应群众需求。"]
        let result = ShenlunQuoteLocator.locate(
            excerpt: "推进基层治理需要精准回应群众需求",
            hintedParagraphIndex: 0,
            in: paragraphs
        )
        XCTAssertNotNil(result)
    }
}
