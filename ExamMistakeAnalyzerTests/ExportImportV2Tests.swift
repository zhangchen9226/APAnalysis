import XCTest
@testable import ExamMistakeAnalyzer

final class ExportImportV2Tests: XCTestCase {

    func testV1FixtureDecodesThroughDecodeIfPresent() throws {
        let dtos: [QuestionDTO] = try FixtureLoader.decode("question-export-v1")
        XCTAssertEqual(dtos.count, 2)
        XCTAssertNil(dtos[0].analysisV2)
        XCTAssertNil(dtos[0].analysisSchemaVersion)
        let model = dtos[0].toModel()
        XCTAssertEqual(model.questionStem, "（V1 旧记录）基层治理要深入一线，才能让公共服务更加精准。")
        XCTAssertEqual(model.errorType, "关键词忽略")
        XCTAssertNil(model.analysisV2)
    }

    func testV2RoundTripPreservesAnalysis() throws {
        let record = QuestionRecord()
        record.applyAnalysisV2(.fixture, metadata: .fixture)
        let data = try ExportImportService.export([record])
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let dtos = try decoder.decode([QuestionDTO].self, from: data)
        XCTAssertEqual(dtos.count, 1)
        XCTAssertEqual(dtos[0].analysisV2, .fixture)
        let restored = dtos[0].toModel()
        XCTAssertEqual(restored.analysisV2, .fixture)
        XCTAssertEqual(restored.analysisSchemaVersion, 2)
        XCTAssertEqual(restored.analysisErrorCodeRaw, ErrorCategory.keywordIgnored.rawValue)
    }

    func testV2ExportNeverContainsLegacyRawResponseSentinel() throws {
        let record = QuestionRecord(aiAnalysis: "RAW_RESPONSE_SENTINEL")
        record.applyAnalysisV2(.fixture, metadata: .fixture)
        let data = try ExportImportService.export([record])
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("RAW_RESPONSE_SENTINEL"))
    }

    func testV1RecordStillExportsLegacyAnalysisText() throws {
        let record = QuestionRecord(aiAnalysis: "旧版原始文本", errorType: "关键词忽略")
        let data = try ExportImportService.export([record])
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("旧版原始文本"))
    }
}
