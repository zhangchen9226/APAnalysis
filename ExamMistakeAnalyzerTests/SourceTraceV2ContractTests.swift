import XCTest
@testable import ExamMistakeAnalyzer

final class SourceTraceV2ContractTests: XCTestCase {

    func testVerifiedDecisionRequiresFetchedBodyAndClosedSourceChain() throws {
        var result = SourceTraceArtifactV2.fixture(resolution: .verifiedSource)
        result.candidates[0].fetchStatus = .notFetched
        XCTAssertThrowsError(try result.validatedForPersistence())

        result.candidates[0].fetchStatus = .succeeded
        result.decision.hasUnresolvedUpstream = true
        XCTAssertThrowsError(try result.validatedForPersistence())
    }

    func testValidVerifiedArtifactPassesPersistenceGate() throws {
        let result = SourceTraceArtifactV2.fixture(resolution: .verifiedSource)
        XCTAssertNoThrow(try result.validatedForPersistence())
    }

    func testCodableRoundTrip() throws {
        let artifact = SourceTraceArtifactV2.fixture(resolution: .probableSource)
        let data = try JSONEncoder().encode(artifact)
        let decoded = try JSONDecoder().decode(SourceTraceArtifactV2.self, from: data)
        XCTAssertEqual(decoded, artifact)
        XCTAssertEqual(decoded.schemaVersion, 2)
    }

    func testExcerptOver160CharactersRejected() throws {
        var artifact = SourceTraceArtifactV2.fixture(resolution: .probableSource)
        artifact.candidates[0].evidence[0].excerpt = String(repeating: "长", count: 161)
        XCTAssertThrowsError(try artifact.validatedForPersistence()) { error in
            XCTAssertEqual(error as? SourceTraceValidationError, .excerptTooLong)
        }
    }

    func testNonHTTPURLRejected() throws {
        var artifact = SourceTraceArtifactV2.fixture(resolution: .probableSource)
        artifact.candidates[0].url = "file:///etc/passwd"
        XCTAssertThrowsError(try artifact.validatedForPersistence()) { error in
            XCTAssertEqual(error as? SourceTraceValidationError, .nonHTTPURL("file:///etc/passwd"))
        }
    }
}

// MARK: - 测试夹具

extension SourceTraceArtifactV2 {
    static func fixture(resolution: SourceTraceResolution) -> SourceTraceArtifactV2 {
        let candidate = CandidatePageEvidence(
            id: "candidate-1",
            url: "https://example.com/article/1",
            finalURL: "https://example.com/article/1",
            title: "合成标题",
            siteName: "合成站点",
            publishedDateText: "2026-08-01",
            fetchStatus: .succeeded,
            bodyCoverage: 0.7,
            anchors: ["锚点一", "锚点二"],
            evidence: [
                TraceEvidence(kind: .byline, excerpt: "作者：合成作者", pageID: "candidate-1"),
                TraceEvidence(kind: .publishedDate, excerpt: "2026-08-01", pageID: "candidate-1")
            ]
        )
        return SourceTraceArtifactV2(
            stemHash: "deadbeef",
            attemptID: "attempt-1",
            queryRuns: [
                SearchRunEvidence(
                    query: "公共服务 基层治理",
                    provider: "baidu",
                    requestID: "req-1",
                    candidateIDs: ["candidate-1"],
                    status: "ok"
                )
            ],
            candidates: [candidate],
            edges: [],
            decision: SourceTraceDecisionV2(
                resolution: resolution,
                selectedCandidateID: resolution == .verifiedSource ? "candidate-1" : nil,
                confidence: resolution == .verifiedSource ? 0.95 : 0.5,
                hasUnresolvedUpstream: false,
                reasonCodes: ["coverage", "anchors"],
                evidenceFamilies: ["byline", "date"]
            ),
            createdAt: .fixture
        )
    }
}
