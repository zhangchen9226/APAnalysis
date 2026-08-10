import XCTest
@testable import ExamMistakeAnalyzer

final class SourceTraceEngineTests: XCTestCase {
    private let clozeStem = "依次填入画横线部分最恰当的一项是：数字技术正在深刻改变公共服务的供给方式，也在重塑社会治理的基本逻辑。"

    func testClozeFallbackRequiresBlankInstructionAndWordOptions() {
        XCTAssertTrue(SourceTraceEngine.isCloze(
            stem: "依次填入画横线部分最恰当的一项是：文化需要不断____，才能保持活力。",
            options: ["传承 创新", "延续 固守", "传播 停滞", "继承 重复"],
            aiSubtype: nil
        ))
        XCTAssertFalse(SourceTraceEngine.isCloze(
            stem: "这段文字意在说明什么？",
            options: ["文化创新", "城市治理", "人才培养", "生态保护"],
            aiSubtype: nil
        ))
    }

    func testAISubtypeOverridesFallbackHeuristic() {
        XCTAssertTrue(SourceTraceEngine.isCloze(
            stem: "依次填入下列文段中最恰当的词语，OCR 未识别出横线",
            options: ["传承", "延续", "传播", "继承"],
            aiSubtype: .cloze
        ))
        XCTAssertFalse(SourceTraceEngine.isCloze(
            stem: "依次填入画横线部分最恰当的一项是：____。",
            options: ["A", "B", "C", "D"],
            aiSubtype: .other
        ))
    }

    func testQueriesContainAtMostThreeDistinctDecoratedPassages() {
        let queries = SourceTraceEngine.queries(for: clozeStem)

        XCTAssertFalse(queries.isEmpty)
        XCTAssertLessThanOrEqual(queries.count, SourceTracingService.maxSearchQueries)
        XCTAssertEqual(Set(queries).count, queries.count)
        XCTAssertTrue(queries.allSatisfy { $0.contains("\"") })
        XCTAssertTrue(queries.allSatisfy { $0.contains("-题库") })
        XCTAssertTrue(queries.allSatisfy { !$0.contains("依次填入") })
        // 序列应覆盖主查询；补搜侧至少有媒体加权或 site
        XCTAssertTrue(
            queries.contains(where: { $0.contains("人民日报") || $0.contains("site:") })
        )
    }


    func testNormalizedURLRemovesTrackingAndFragment() {
        XCTAssertEqual(
            SourceTraceEngine.normalizedURL("https://example.com/a?utm_source=x&id=7#from"),
            "https://example.com/a?id=7"
        )
        XCTAssertNil(SourceTraceEngine.normalizedURL("javascript:alert(1)"))
    }

    func testRankExcludesQuestionBankAndPenalizesExplicitRepost() {
        let passage = "文化需要不断创新才能保持活力并形成面向未来的公共表达方式"
        let candidates = [
            SourceCandidate(
                title: "文化活力",
                url: "https://exam.example.com/tiku/1",
                siteName: "学习平台",
                snippet: passage,
                publishedAtText: "2024-01-01"
            ),
            SourceCandidate(
                title: "转载：让文化焕发活力",
                url: "https://news.example.com/repost",
                siteName: "某网",
                snippet: "来源：人民日报 \(passage)",
                publishedAtText: "2024-01-02"
            ),
            SourceCandidate(
                title: "让文化焕发活力",
                url: "https://paper.people.com.cn/original",
                siteName: "人民日报",
                snippet: passage,
                publishedAtText: "2024-01-01"
            )
        ]

        let ranked = SourceTraceEngine.rank(candidates, against: passage)

        XCTAssertEqual(ranked.first?.url, "https://paper.people.com.cn/original")
        XCTAssertFalse(ranked.contains { $0.url.contains("exam.example.com") })
        XCTAssertEqual(
            ranked.first { $0.url.contains("repost") }?.exclusionReason,
            "页面标明转载或其他来源"
        )
    }

    func testAssessmentCannotSelectURLOutsideCandidates() {
        let candidates = [
            SourceCandidate(
                title: "原文",
                url: "https://a.example/original",
                siteName: "A",
                snippet: "连续匹配原文片段",
                publishedAtText: "2024-01-01",
                score: 0.9
            )
        ]
        let assessment = SourceAssessment(
            confirmed: true,
            selectedURL: "https://invented.example/x",
            confidence: 0.99,
            evidence: "模型生成链接",
            rejectionSummary: "",
            hasSourceChainGap: false
        )

        XCTAssertEqual(
            SourceTraceEngine.validatedResult(
                assessment: assessment,
                candidates: candidates
            ).status,
            .unconfirmed
        )
    }

    func testSnippetOnlyNeverConfirms() {
        let candidate = SourceCandidate(
            title: "原文",
            url: "https://a.example/original",
            siteName: "权威媒体",
            snippet: "连续匹配原文片段",
            publishedAtText: "2024-01-01",
            score: 0.9
        )
        let assessment = SourceAssessment(
            confirmed: true,
            selectedURL: candidate.url,
            confidence: 0.91,
            evidence: "正文连续匹配，且未发现转载标记",
            rejectionSummary: "其他候选发布时间更晚",
            hasSourceChainGap: false
        )

        let result = SourceTraceEngine.validatedResult(
            assessment: assessment,
            candidates: [candidate]
        )

        XCTAssertEqual(result.status, .unconfirmed)
        XCTAssertTrue(result.evidence.contains("较可能来源"))
        XCTAssertTrue(result.evidence.contains("其他候选发布时间更晚"))
    }
}
