import XCTest
@testable import ExamMistakeAnalyzer

final class AIAnalysisV2Tests: XCTestCase {

    func testCoreAnalysisRoundTripsWithoutLegacyFields() throws {
        let value = AIAnalysisV2.fixture(
            headline: "未抓住转折后的结论句",
            evidence: ["题干用“但”转向后半段"],
            actions: [.init(action: "练习10道转折主旨题", trigger: "看到但、然而、却", check: "先口述主旨")]
        )
        let data = try JSONEncoder().encode(value)
        XCTAssertEqual(try JSONDecoder().decode(AIAnalysisV2.self, from: data), value)
    }

    func testDefaultSchemaVersionIsTwo() {
        XCTAssertEqual(AIAnalysisV2.fixture().schemaVersion, 2)
    }

    func testV2EncodingUsesStableEnumRawValues() throws {
        let value = AIAnalysisV2.fixture()
        let data = try JSONEncoder().encode(value)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let diagnosis = try XCTUnwrap(object["diagnosis"] as? [String: Any])
        XCTAssertEqual(diagnosis["errorCode"] as? String, ErrorCategory.keywordIgnored.rawValue)
        XCTAssertEqual(diagnosis["thinkingCode"] as? String, ThinkingErrorCode.evidenceSkipped.rawValue)
    }
}

// MARK: - 测试夹具

extension AIAnalysisV2 {
    static func fixture(
        headline: String,
        evidence: [String],
        actions: [AnalysisAction]
    ) -> AIAnalysisV2 {
        AIAnalysisV2(
            diagnosis: AnalysisDiagnosis(
                errorCode: .keywordIgnored,
                thinkingCode: .evidenceSkipped,
                headline: headline,
                evidence: evidence,
                confidence: 0.8,
                missingInputs: []
            ),
            contrast: AnswerContrast(
                userChoice: "A",
                correctChoice: "B",
                decisiveDifference: "题干用“但”转向后半段"
            ),
            solution: AnalysisSolution(key: "先圈转折词，再读结论句", steps: []),
            actions: actions,
            knowledgeTags: ["转折关系"],
            trap: "转折后的内容才是作者观点",
            optionNotes: []
        )
    }

    static func fixture() -> AIAnalysisV2 {
        fixture(
            headline: "未抓住转折后的结论句",
            evidence: ["题干用“但”转向后半段"],
            actions: [.init(action: "练习10道转折主旨题", trigger: "看到但、然而、却", check: "先口述主旨")]
        )
    }
}
