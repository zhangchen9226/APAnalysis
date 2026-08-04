import XCTest
@testable import ExamMistakeAnalyzer

@MainActor
final class SourceTraceV2PersistenceTests: XCTestCase {

    func testArtifactRoundTripsThroughRecord() {
        let record = QuestionRecord()
        record.sourceTraceV2Artifact = .fixture(resolution: .probableSource)
        XCTAssertEqual(record.sourceTraceV2Artifact, .fixture(resolution: .probableSource))
    }

    func testApplyVerifiedWritesLegacyConfirmedProjection() throws {
        let record = QuestionRecord()
        try record.applySourceTraceV2(.fixture(resolution: .verifiedSource))
        XCTAssertEqual(record.sourceTraceStatus, SourceTraceStatus.confirmed.rawValue)
        XCTAssertEqual(record.sourceTraceResult.status, .confirmed)
        XCTAssertEqual(record.sourceTraceSchemaVersion, 2)
        XCTAssertEqual(record.sourceTracePipelineVersion, "v2.0.0")
    }

    func testApplyUnresolvedWritesLegacyUnconfirmedProjection() throws {
        let record = QuestionRecord()
        try record.applySourceTraceV2(.fixture(resolution: .unresolved))
        XCTAssertEqual(record.sourceTraceStatus, SourceTraceStatus.unconfirmed.rawValue)
    }

    func testVerifiedGateRejectsUnfetchedBody() {
        var artifact = SourceTraceArtifactV2.fixture(resolution: .verifiedSource)
        artifact.candidates[0].fetchStatus = .notFetched
        let record = QuestionRecord()
        XCTAssertThrowsError(try record.applySourceTraceV2(artifact))
        XCTAssertNil(record.sourceTraceV2Artifact)
    }

    func testExportImportCarriesV2MetadataWithoutFullBodies() throws {
        let record = QuestionRecord()
        try record.applySourceTraceV2(.fixture(resolution: .probableSource))
        let data = try ExportImportService.export([record])
        let dtos = try JSONDecoder().decode([QuestionDTO].self, from: data)
        XCTAssertEqual(dtos[0].sourceTraceArtifactV2, .fixture(resolution: .probableSource))
        let restored = dtos[0].toModel()
        XCTAssertEqual(restored.sourceTraceV2Artifact, .fixture(resolution: .probableSource))
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("完整文章正文"))
    }
}
