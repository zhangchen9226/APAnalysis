import XCTest
@testable import ExamMistakeAnalyzer

final class SourceTraceTelemetryTests: XCTestCase {

    func testTelemetryContainsNoKeyStemOrFullArticle() throws {
        let event = SourceTraceTelemetryEvent.make(from: .fixtureWithSecrets)
        let json = String(data: try JSONEncoder().encode(event), encoding: .utf8)!
        XCTAssertFalse(json.contains("sk-"))
        XCTAssertFalse(json.contains("完整题干"))
        XCTAssertFalse(json.contains("完整文章正文"))
    }

    func testTelemetryOnlyCarriesWhitelistedFields() throws {
        let event = SourceTraceTelemetryEvent.make(
            from: .fixture(resolution: .verifiedSource),
            v1Status: "confirmed",
            selectedURLsAgree: true,
            latencyMilliseconds: 4_200
        )
        XCTAssertEqual(event.resolution, SourceTraceResolution.verifiedSource.rawValue)
        XCTAssertEqual(event.v1Status, "confirmed")
        XCTAssertEqual(event.selectedURLsAgree, true)
        XCTAssertEqual(event.latencyBucketMS, 6_000)
        XCTAssertEqual(event.candidateCount, 1)
    }

    func testLatencyBucketsAreStable() {
        XCTAssertEqual(SourceTraceTelemetryEvent.make(from: .fixture(resolution: .notFound), latencyMilliseconds: 500).latencyBucketMS, 1_000)
        XCTAssertEqual(SourceTraceTelemetryEvent.make(from: .fixture(resolution: .notFound), latencyMilliseconds: 18_000).latencyBucketMS, 20_000)
    }
}

// MARK: - 测试夹具

extension SourceTraceArtifactV2 {
    static var fixtureWithSecrets: SourceTraceArtifactV2 {
        var artifact = fixture(resolution: .probableSource)
        artifact.candidates[0].evidence.append(
            TraceEvidence(kind: .bodyMatch, excerpt: "sk-secret完整题干完整文章正文", pageID: "candidate-1")
        )
        return artifact
    }
}
