import XCTest
@testable import ExamMistakeAnalyzer

final class SourceEvidenceScorerTests: XCTestCase {

    func testCoverageFromMergedSnippetsUnion() {
        let stem = "数字技术正在深刻改变公共服务的供给方式，也在重塑社会治理的基本逻辑。"
        let hit1 = CandidateHit(
            candidate: SourceCandidate(
                title: "报道",
                url: "https://a.example/x",
                siteName: "A",
                snippet: "数字技术正在深刻改变公共服务的供给方式",
                publishedAtText: "2024-01-01"
            )
        )
        let hit2 = CandidateHit(
            candidate: SourceCandidate(
                title: "报道",
                url: "https://a.example/x",
                siteName: "A",
                snippet: "也在重塑社会治理的基本逻辑",
                publishedAtText: "2024-01-01"
            )
        )

        let merged = SourceCandidateMerger.merge([hit1, hit2])[0]
        let score = SourceEvidenceScorer.score(candidate: merged, against: stem)
        XCTAssertGreaterThanOrEqual(score.coverage, 0.99)
    }

    func testRepostPenaltyLowersTotal() {
        let stem = "文化需要不断创新才能保持活力并形成面向未来的公共表达方式"
        let clean = CandidateHit(
            candidate: SourceCandidate(
                title: "文化活力",
                url: "https://a.example/x",
                siteName: "A",
                snippet: stem,
                publishedAtText: "2024-01-01"
            )
        )
        let repost = CandidateHit(
            candidate: SourceCandidate(
                title: "转载",
                url: "https://b.example/y",
                siteName: "B",
                snippet: "来源：人民日报 \(stem)",
                publishedAtText: "2024-01-01"
            )
        )

        let cleanScore = SourceEvidenceScorer.score(
            candidate: SourceCandidateMerger.merge([clean])[0],
            against: stem
        )
        let repostScore = SourceEvidenceScorer.score(
            candidate: SourceCandidateMerger.merge([repost])[0],
            against: stem
        )
        XCTAssertEqual(repostScore.repostPenalty, 0.15)
        XCTAssertGreaterThan(cleanScore.total, repostScore.total)
    }

    func testBodyEvidenceRaisesCoverage() {
        let stem = "基层治理要精准回应群众需求，才能让公共服务更有温度。"
        let hit = CandidateHit(
            candidate: SourceCandidate(
                title: "报道",
                url: "https://a.example/x",
                siteName: "A",
                snippet: "基层治理要精准回应",
                publishedAtText: "2024-01-01"
            )
        )
        let merged = SourceCandidateMerger.merge([hit])[0]
        let withoutBody = SourceEvidenceScorer.score(candidate: merged, against: stem)
        let withBody = SourceEvidenceScorer.score(
            candidate: merged,
            against: stem,
            body: "基层治理要精准回应群众需求，才能让公共服务更有温度。"
        )
        XCTAssertGreaterThan(withBody.coverage, withoutBody.coverage)
    }
}
