import XCTest
import SwiftData
@testable import ExamMistakeAnalyzer

@MainActor
final class AnalysisPersistenceTests: XCTestCase {

    func testLegacyRecordRemainsReadableWithoutV2JSON() {
        let record = QuestionRecord(errorType: "关键词忽略", thinkingBug: "忽略了转折")
        XCTAssertNil(record.analysisV2)
        XCTAssertEqual(record.legacyAnalysisProjection.diagnosis.errorCode, .keywordIgnored)
    }

    func testFailedReanalysisDoesNotEraseValidV2() {
        let record = QuestionRecord()
        record.applyAnalysisV2(.fixture(headline: "旧的有效诊断"), metadata: .fixture)
        record.applyAnalysisOutcome(.degraded(errors: [.missingDiagnosis], metadata: .fixture))
        XCTAssertEqual(record.analysisV2?.diagnosis.headline, "旧的有效诊断")
        XCTAssertEqual(record.analysisStateRaw, "degraded")
    }

    func testApplyAnalysisV2WritesStableProjection() {
        let record = QuestionRecord()
        record.applyAnalysisV2(.fixture, metadata: .fixture)
        XCTAssertEqual(record.analysisSchemaVersion, 2)
        XCTAssertEqual(record.analysisErrorCodeRaw, ErrorCategory.keywordIgnored.rawValue)
        XCTAssertEqual(record.analysisThinkingCodeRaw, ThinkingErrorCode.evidenceSkipped.rawValue)
        XCTAssertEqual(record.analysisCoreSummary, "未抓住转折后的结论句")
        XCTAssertEqual(record.errorType, ErrorCategory.keywordIgnored.rawValue)
        XCTAssertEqual(record.thinkingBug, ThinkingErrorCode.evidenceSkipped.rawValue)
    }

    func testInMemorySwiftDataRoundTrip() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: QuestionRecord.self, configurations: config)
        let context = ModelContext(container)

        let legacy = QuestionRecord(questionStem: "旧题")
        let v2 = QuestionRecord(questionStem: "新题")
        v2.applyAnalysisV2(.fixture, metadata: .fixture)
        context.insert(legacy)
        context.insert(v2)
        try context.save()

        let fetched = try context.fetch(FetchDescriptor<QuestionRecord>())
        XCTAssertEqual(fetched.count, 2)
        let fetchedV2 = fetched.first { $0.questionStem == "新题" }
        XCTAssertEqual(fetchedV2?.analysisV2, .fixture)
        XCTAssertNil(fetched.first { $0.questionStem == "旧题" }?.analysisV2)
    }

    func testAnalysisV2JSONRoundTripsThroughComputedProperty() {
        let record = QuestionRecord()
        record.analysisV2 = .fixture
        XCTAssertEqual(record.analysisV2, .fixture)
        record.analysisV2 = nil
        XCTAssertNil(record.analysisV2)
    }
}
