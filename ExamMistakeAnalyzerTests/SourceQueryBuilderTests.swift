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

    func testPrimaryQueryIsQuotedStripsInstructionAndAddsExclusions() {
        let query = SourceQueryBuilder.primaryQuery(
            stem: "依次填入画横线部分最恰当的一项是：数字技术正在深刻改变公共服务的供给方式。"
        )
        XCTAssertTrue(query.contains("\""), "应包含精确引号片段")
        XCTAssertFalse(query.contains("依次填入"))
        for term in SourceQueryBuilder.exclusionTerms {
            XCTAssertTrue(query.contains("-\(term)"), "应排除 \(term)")
        }
        XCTAssertTrue(query.contains("数字技术") || query.contains("公共服务"))
    }

    func testSecondaryQueryOnlyWhenMultipleFragmentsExist() {
        XCTAssertNil(
            SourceQueryBuilder.secondaryQuery(stem: "只有一句足够长的完整句子没有空白时。")
        )
        XCTAssertNotNil(
            SourceQueryBuilder.secondaryQuery(stem: "基层治理要精准回应____，才能让公共服务更加精准有效。")
        )
    }

    func testShortAnchorsAreCompactAndDistinctFromLongPrimary() {
        let stem = """
        数字技术正在深刻改变公共服务的供给方式，也在重塑社会治理的基本逻辑，\
        并推动政府治理体系与治理能力现代化不断迈上新台阶。
        """
        let anchors = SourceQueryBuilder.shortAnchors(from: stem)
        XCTAssertFalse(anchors.isEmpty)
        XCTAssertTrue(anchors.allSatisfy { (12...16).contains($0.count) })

        let shortQuery = SourceQueryBuilder.shortAnchorQuery(stem: stem)
        XCTAssertNotNil(shortQuery)
        XCTAssertNotEqual(shortQuery, SourceQueryBuilder.primaryQuery(stem: stem))
        XCTAssertTrue(shortQuery?.contains("-题库") == true)
    }

    func testMediaBoostQueryContainsOutletNamesAndExclusions() {
        let stem = "基层治理必须坚持问题导向，把群众的急难愁盼放在心上，才能让公共服务更加精准有效。"
        let query = SourceQueryBuilder.mediaBoostQuery(stem: stem)
        XCTAssertNotNil(query)
        XCTAssertTrue(query?.contains("人民日报") == true)
        XCTAssertTrue(query?.contains(" OR ") == true)
        XCTAssertTrue(query?.contains("-粉笔") == true)
    }

    func testMediaSiteQueryUsesPreferredHost() {
        let stem = "基层治理必须坚持问题导向，把群众的急难愁盼放在心上，才能让公共服务更加精准有效。"
        let query = SourceQueryBuilder.mediaSiteQuery(stem: stem)
        XCTAssertNotNil(query)
        XCTAssertTrue(query?.contains("site:people.com.cn") == true)
        XCTAssertTrue(query?.contains("-题库") == true)

        let xinhua = SourceQueryBuilder.mediaSiteQuery(stem: stem, siteHost: "xinhuanet.com")
        XCTAssertTrue(xinhua?.contains("site:xinhuanet.com") == true)
    }

    func testAttributedSourceQueryPrefersShortAnchor() {
        let stem = """
        数字技术正在深刻改变公共服务的供给方式，也在重塑社会治理的基本逻辑，\
        并推动政府治理体系与治理能力现代化不断迈上新台阶。
        """
        let query = SourceQueryBuilder.attributedSourceQuery(stem: stem, sourceName: "人民日报")
        XCTAssertNotNil(query)
        XCTAssertTrue(query?.contains("人民日报") == true)
        XCTAssertTrue(query?.contains("-华图") == true)
    }
}
