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

        XCTAssertLessThanOrEqual(queries.count, 3)
        XCTAssertEqual(Set(queries).count, queries.count)
        XCTAssertLessThanOrEqual(assessedCandidates.count, 5)
        XCTAssertEqual(Set(assessedCandidates.map(\.url)).count, assessedCandidates.count)
        // V1 仅有搜索摘要，不允许“摘要即确认”
        XCTAssertEqual(result.status, .unconfirmed)
        XCTAssertEqual(result.sourceURL, "")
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
