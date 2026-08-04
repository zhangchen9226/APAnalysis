import XCTest
@testable import ExamMistakeAnalyzer

@MainActor
final class SourceTraceShadowRunTests: XCTestCase {

    override func setUp() {
        super.setUp()
        SourceTraceTelemetryProbe.shared.reset()
    }

    func testTechnicalFailureIsNotDisplayedAsUnconfirmed() {
        let state = SourceTraceCoordinator.fixture(result: .failure(.providerUnavailable)).presentationState
        XCTAssertEqual(state, .technicalFailure)
    }

    func testShadowResultNeverOverwritesVisibleV1Result() async {
        let record = QuestionRecord.fixture(sourceTraceV1Status: .confirmed)
        await SourceTraceCoordinator.shadowFixture.run(on: record)
        XCTAssertEqual(record.sourceTraceResult.status, .confirmed)
        XCTAssertNil(record.sourceTraceV2Artifact)
        XCTAssertEqual(SourceTraceTelemetryProbe.shared.shadowComparisonCount, 1)
    }

    func testShadowFailureEmitsFailureCodeTelemetryWithoutPersisting() async {
        let record = QuestionRecord.fixture(sourceTraceV1Status: .unconfirmed)
        await SourceTraceCoordinator.shadowFailureFixture.run(on: record)
        XCTAssertEqual(record.sourceTraceResult.status, .unconfirmed)
        XCTAssertNil(record.sourceTraceV2Artifact)
        XCTAssertEqual(SourceTraceTelemetryProbe.shared.shadowFailureCount, 1)
    }
}

// MARK: - 遥测探针（测试专用）

final class SourceTraceTelemetryProbe {
    static let shared = SourceTraceTelemetryProbe()
    private(set) var shadowComparisonCount = 0
    private(set) var shadowFailureCount = 0

    func recordComparison() {
        shadowComparisonCount += 1
    }

    func recordFailure() {
        shadowFailureCount += 1
    }

    func reset() {
        shadowComparisonCount = 0
        shadowFailureCount = 0
    }
}

// MARK: - 测试夹具

extension SourceTraceCoordinator {
    static func fixture(
        result: Result<SourceTraceArtifactV2, SourceTraceGatewayError>
    ) -> SourceTraceCoordinator {
        SourceTraceCoordinator(capturedResult: result)
    }

    static var shadowFixture: SourceTraceCoordinator {
        SourceTraceCoordinator(
            traceRunner: { _ in .fixture(resolution: .verifiedSource) },
            telemetry: { _ in SourceTraceTelemetryProbe.shared.recordComparison() }
        )
    }

    static var shadowFailureFixture: SourceTraceCoordinator {
        SourceTraceCoordinator(
            traceRunner: { _ in throw SourceTraceGatewayError.timeout },
            telemetry: { _ in SourceTraceTelemetryProbe.shared.recordFailure() }
        )
    }
}

extension QuestionRecord {
    static func fixture(sourceTraceV1Status: SourceTraceStatus) -> QuestionRecord {
        let record = QuestionRecord(
            questionStem: "（合成）基层治理要____，才能让公共服务更加精准有效。"
        )
        record.applySourceTrace(SourceTraceResult(status: sourceTraceV1Status, checkedAt: .fixture))
        return record
    }
}
