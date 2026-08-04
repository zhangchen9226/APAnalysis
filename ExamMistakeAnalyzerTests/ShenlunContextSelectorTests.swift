import XCTest
@testable import ExamMistakeAnalyzer

final class ShenlunContextSelectorTests: XCTestCase {

    func testCompleteContextIncludesTailMarker() {
        var paragraphs = (0..<20).map { "第\($0)段：推进基层治理需要精准回应群众需求。" }
        paragraphs.append("TAIL_MARKER_AFTER_900")
        let article = OpinionArticle.fixture(paragraphs: paragraphs)
        let context = ShenlunContextSelector.context(for: article)
        XCTAssertTrue(context.isComplete)
        XCTAssertTrue(context.sections.contains { $0.text.contains("TAIL_MARKER_AFTER_900") })
    }

    func testLongArticleSelectsFirstLastAndKeepsOriginalIndexes() {
        let paragraphs = (0..<100).map { "第\($0)段：" + String(repeating: "长文内容", count: 30) }
        let article = OpinionArticle.fixture(paragraphs: paragraphs)
        let context = ShenlunContextSelector.context(for: article)
        XCTAssertFalse(context.isComplete)
        XCTAssertEqual(context.sections.first?.originalIndex, 0)
        XCTAssertEqual(context.sections.last?.originalIndex, 99)
        XCTAssertTrue(context.sections.allSatisfy { $0.originalIndex < paragraphs.count })
        XCTAssertLessThanOrEqual(context.sections.count, 6)
    }

    func testFingerprintIsDeterministic() {
        let article = OpinionArticle.fixture(paragraphs: ["第一段", "第二段"])
        XCTAssertEqual(
            ShenlunContextSelector.context(for: article).fingerprint,
            ShenlunContextSelector.context(for: article).fingerprint
        )
    }
}
