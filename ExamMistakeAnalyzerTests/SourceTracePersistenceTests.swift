import XCTest
@testable import ExamMistakeAnalyzer

final class SourceTracePersistenceTests: XCTestCase {
    func testQuestionRecordRoundTripsSourceTraceResult() throws {
        let record = QuestionRecord(questionStem: "题干")
        let expected = SourceTraceResult(
            status: .confirmed,
            sourceTitle: "原始文章",
            sourceURL: "https://example.com/original",
            sourceSiteName: "权威媒体",
            sourcePublishedAtText: "2024-02-03",
            confidence: 0.91,
            evidence: "连续正文和发布时间均吻合",
            candidates: [
                SourceCandidate(
                    title: "原始文章",
                    url: "https://example.com/original",
                    siteName: "权威媒体",
                    snippet: "正文",
                    publishedAtText: "2024-02-03",
                    score: 0.88
                )
            ],
            checkedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )

        record.applySourceTrace(expected)

        XCTAssertEqual(record.sourceTraceResult, expected)
        XCTAssertEqual(record.sourceTraceStatus, SourceTraceStatus.confirmed.rawValue)
        XCTAssertEqual(record.sourceURL, "https://example.com/original")
    }

    func testQuestionDTOExportsAndImportsSourceTraceButNoCredential() throws {
        let record = QuestionRecord(questionStem: "题干")
        record.applySourceTrace(SourceTraceResult(
            status: .unconfirmed,
            confidence: 0.42,
            evidence: "只找到转载页面",
            candidates: [
                SourceCandidate(
                    title: "转载页",
                    url: "https://example.com/repost",
                    siteName: "聚合站",
                    snippet: "来源：某报",
                    publishedAtText: "",
                    score: 0.3,
                    exclusionReason: "页面标明转载或其他来源"
                )
            ],
            checkedAt: .now
        ))

        let data = try JSONEncoder().encode(QuestionDTO(record))
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertFalse(text.contains("apiKey"))
        XCTAssertFalse(text.contains("baiduSearchAPIKey"))

        let decoded = try JSONDecoder().decode(QuestionDTO.self, from: data).toModel()
        XCTAssertEqual(decoded.sourceTraceResult.status, .unconfirmed)
        XCTAssertEqual(decoded.sourceTraceResult.candidates.count, 1)
    }

    func testLegacyQuestionDTOWithoutSourceFieldsStillDecodes() throws {
        let currentData = try JSONEncoder().encode(QuestionDTO(QuestionRecord(questionStem: "旧题目")))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: currentData) as? [String: Any])
        json.keys.filter { $0.hasPrefix("source") }.forEach { json.removeValue(forKey: $0) }
        let legacyData = try JSONSerialization.data(withJSONObject: json)

        let decoded = try JSONDecoder().decode(QuestionDTO.self, from: legacyData).toModel()

        XCTAssertEqual(decoded.questionStem, "旧题目")
        XCTAssertEqual(decoded.sourceTraceResult.status, .pending)
    }
}
