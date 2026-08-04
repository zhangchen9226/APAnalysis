import XCTest
@testable import ExamMistakeAnalyzer

final class SourceQueryBuilderTests: XCTestCase {

    func testNormalizationCollapsesWhitespaceAndUnifiesBlanks() {
        let normalized = SourceQueryBuilder.normalizedText("公共服务，____  服务群众，—— 精准有效。")
        XCTAssertFalse(normalized.contains("  "))
        XCTAssertFalse(normalized.contains("——"))
        XCTAssertEqual(normalized.components(separatedBy: "____").count - 1, 2)
    }

    func testFragmentsAvoidBlankArea() {
        let fragments = SourceQueryBuilder.fragments(from: "基层治理要____，才能让公共服务更加精准有效。")
        XCTAssertFalse(fragments.contains { $0.contains("____") })
        XCTAssertTrue(fragments.contains { $0.contains("公共服务") })
    }

    func testRestoredFragmentUsesCorrectOption() {
        let fragments = SourceQueryBuilder.fragments(
            from: "基层治理要____，才能让公共服务更加精准有效。",
            correctOption: "精细"
        )
        XCTAssertTrue(fragments.contains { $0.contains("精细") })
    }

    func testPrimaryQueryIsQuotedAndStripsInstruction() {
        let query = SourceQueryBuilder.primaryQuery(
            stem: "依次填入画横线部分最恰当的一项是：数字技术正在深刻改变公共服务的供给方式。"
        )
        XCTAssertTrue(query.hasPrefix("\"") && query.hasSuffix("\""))
        XCTAssertFalse(query.contains("依次填入"))
    }

    func testSecondaryQueryOnlyWhenMultipleFragmentsExist() {
        XCTAssertNil(
            SourceQueryBuilder.secondaryQuery(stem: "只有一句足够长的完整句子没有空白时。")
        )
        XCTAssertNotNil(
            SourceQueryBuilder.secondaryQuery(stem: "基层治理要精准回应____，才能让公共服务更加精准有效。")
        )
    }
}
