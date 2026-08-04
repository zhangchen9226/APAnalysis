import XCTest
@testable import ExamMistakeAnalyzer

final class SourceCandidateMergerTests: XCTestCase {

    func testNormalizedURLKeepsFunctionalSourceParam() {
        XCTAssertEqual(
            SourceCandidateMerger.normalizedURL(
                "https://Example.com/a?source=people&utm_campaign=x#frag"
            ),
            "https://example.com/a?source=people"
        )
    }

    func testNormalizedURLRemovesTrackingAllowlist() {
        XCTAssertEqual(
            SourceCandidateMerger.normalizedURL(
                "https://a.example/x?spm=1&ref=2&share_token=3&id=7"
            ),
            "https://a.example/x?id=7"
        )
    }

    func testNormalizedURLRejectsNonHTTP() {
        XCTAssertNil(SourceCandidateMerger.normalizedURL("file:///etc/passwd"))
    }

    func testMergePreservesAllSnippetsAndQueryAttribution() {
        let hit1 = CandidateHit(
            candidate: SourceCandidate(
                title: "报道",
                url: "https://a.example/x?utm_a=1",
                siteName: "A",
                snippet: "片段一",
                publishedAtText: "2024-01-01"
            ),
            provider: "baidu",
            queryID: "q1"
        )
        let hit2 = CandidateHit(
            candidate: SourceCandidate(
                title: "报道",
                url: "https://a.example/x?utm_b=2",
                siteName: "A",
                snippet: "片段二",
                publishedAtText: "2024-01-01"
            ),
            provider: "baidu",
            queryID: "q2"
        )

        let merged = SourceCandidateMerger.merge([hit1, hit2])
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged[0].snippets, ["片段一", "片段二"])
        XCTAssertEqual(merged[0].queryIDs, ["q1", "q2"])
        XCTAssertEqual(merged[0].providers, ["baidu"])
        XCTAssertEqual(merged[0].bestProviderRanks["baidu"], 1)
    }

    func testMergeKeepsConflictingDatesExplicit() {
        let hit1 = CandidateHit(
            candidate: SourceCandidate(
                title: "报道",
                url: "https://a.example/x",
                siteName: "A",
                snippet: "s1",
                publishedAtText: "2024-01-01"
            )
        )
        let hit2 = CandidateHit(
            candidate: SourceCandidate(
                title: "报道",
                url: "https://a.example/x",
                siteName: "A",
                snippet: "s2",
                publishedAtText: "2024-02-02"
            )
        )

        let merged = SourceCandidateMerger.merge([hit1, hit2])
        XCTAssertEqual(merged[0].publishedDateTexts, ["2024-01-01", "2024-02-02"])
        XCTAssertTrue(merged[0].conflicts.contains("日期不一致"))
    }
}
