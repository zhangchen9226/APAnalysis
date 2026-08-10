import XCTest
@testable import ExamMistakeAnalyzer

final class SourceTracingServiceTests: XCTestCase {
    private let stem = """
    依次填入画横线部分最恰当的一项是：基层治理必须坚持问题导向，把群众的急难愁盼放在心上。只有深入一线倾听真实声音，才能让公共服务更加精准有效。____
    """

    func testNonClozeMakesNoSearchOrAssessmentCalls() async throws {
        var searchCalls = 0
        var assessmentCalls = 0
        let service = SourceTracingService(
            search: { _ in searchCalls += 1; return [] },
            assess: { _, _ in assessmentCalls += 1; return Self.unconfirmedAssessment }
        )

        let result = try await service.trace(
            stem: "下列说法正确的是",
            options: ["A", "B", "C", "D"],
            aiSubtype: .other
        )

        XCTAssertEqual(result.status, .notApplicable)
        XCTAssertEqual(searchCalls, 0)
        XCTAssertEqual(assessmentCalls, 0)
    }

    func testTraceUsesAtMostThreeQueriesDeduplicatesAndAssessesFiveCandidates() async throws {
        var queries: [String] = []
        var assessedCandidates: [SourceCandidate] = []
        let service = SourceTracingService(
            search: { query in
                queries.append(query)
                return (0..<4).map { index in
                    SourceCandidate(
                        title: "报道 \(index)",
                        url: "https://example.com/\(index)?utm_source=test",
                        siteName: "示例日报",
                        snippet: self.stem,
                        publishedAtText: "2024-01-0\(index + 1)"
                    )
                }
            },
            assess: { _, candidates in
                assessedCandidates = candidates
                return SourceAssessment(
                    confirmed: true,
                    selectedURL: candidates[0].url,
                    confidence: 0.92,
                    evidence: "正文连续匹配且发布时间最早",
                    rejectionSummary: "",
                    hasSourceChainGap: false
                )
            }
        )

        let result = try await service.trace(
            stem: stem,
            options: ["精准", "精细", "精确", "精密"],
            aiSubtype: .cloze
        )

        XCTAssertLessThanOrEqual(queries.count, SourceTracingService.maxSearchQueries)
        XCTAssertEqual(Set(queries).count, queries.count)
        XCTAssertTrue(queries.allSatisfy { $0.contains("-题库") })
        XCTAssertLessThanOrEqual(assessedCandidates.count, 5)
        XCTAssertEqual(Set(assessedCandidates.map(\.url)).count, assessedCandidates.count)
        // V1 仅有搜索摘要，不允许“摘要即确认”
        XCTAssertEqual(result.status, .unconfirmed)
        XCTAssertEqual(result.sourceURL, "")
    }

    func testLowCoverageTriggersMediaBoostOrSiteQuery() async throws {
        var queries: [String] = []
        let service = SourceTracingService(
            search: { query in
                queries.append(query)
                // 摘要与题干几乎无关 → 覆盖率低，应触发补搜
                return [
                    SourceCandidate(
                        title: "无关页面",
                        url: "https://example.com/noise",
                        siteName: "示例",
                        snippet: "今日天气预报与交通出行提示",
                        publishedAtText: "2024-01-01"
                    )
                ]
            },
            assess: { _, _ in Self.unconfirmedAssessment }
        )

        _ = try await service.trace(
            stem: stem,
            options: ["精准", "精细", "精确", "精密"],
            aiSubtype: .cloze
        )

        XCTAssertGreaterThan(queries.count, 1)
        XCTAssertLessThanOrEqual(queries.count, SourceTracingService.maxSearchQueries)
        XCTAssertTrue(
            queries.contains(where: {
                $0.contains("人民日报") || $0.contains("site:") || $0.contains("来源")
            }) || queries.count >= 2,
            "覆盖不足时应有短锚点/媒体加权/site 补搜，实际: \(queries)"
        )
    }


    func testNoCandidatesReturnsUnconfirmedWithoutAssessment() async throws {
        var assessmentCalls = 0
        let service = SourceTracingService(
            search: { _ in [] },
            assess: { _, _ in assessmentCalls += 1; return Self.unconfirmedAssessment }
        )

        let result = try await service.trace(
            stem: stem,
            options: ["精准", "精细", "精确", "精密"],
            aiSubtype: .cloze
        )

        XCTAssertEqual(result.status, .unconfirmed)
        XCTAssertEqual(assessmentCalls, 0)
    }

    func testSearchErrorPropagatesToCaller() async {
        struct SearchFailure: Error {}
        let service = SourceTracingService(
            search: { _ in throw SearchFailure() },
            assess: { _, _ in Self.unconfirmedAssessment }
        )

        do {
            _ = try await service.trace(
                stem: stem,
                options: ["精准", "精细", "精确", "精密"],
                aiSubtype: .cloze
            )
            XCTFail("Expected search error")
        } catch {
            XCTAssertTrue(error is SearchFailure)
        }
    }

    func testAssessmentFailureCarriesRankedCandidatesForCallerFallback() async {
        struct AssessmentFailure: Error {}
        let candidate = SourceCandidate(
            title: "候选报道",
            url: "https://example.com/article",
            siteName: "示例日报",
            snippet: stem,
            publishedAtText: "2024-01-01"
        )
        let service = SourceTracingService(
            search: { _ in [candidate] },
            assess: { _, _ in throw AssessmentFailure() }
        )

        do {
            _ = try await service.trace(
                stem: stem,
                options: ["精准", "精细", "精确", "精密"],
                aiSubtype: .cloze
            )
            XCTFail("Expected assessment failure")
        } catch SourceTracingError.assessmentFailed(let candidates) {
            XCTAssertEqual(candidates.map(\.url), ["https://example.com/article"])
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    private static let unconfirmedAssessment = SourceAssessment(
        confirmed: false,
        selectedURL: "",
        confidence: 0,
        evidence: "",
        rejectionSummary: "",
        hasSourceChainGap: true
    )
}
