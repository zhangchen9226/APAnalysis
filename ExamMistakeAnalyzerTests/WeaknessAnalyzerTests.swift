import XCTest
@testable import ExamMistakeAnalyzer

final class WeaknessAnalyzerTests: XCTestCase {

    func testWeaknessRankingUsesStableCodesAndSampleCount() {
        let records = (0..<6).map { index in
            QuestionRecord.fixture(
                errorCode: .keywordIgnored,
                headline: "漏看关键词 \(index)"
            )
        }
        let result = WeaknessAnalyzer().rank(records: records, events: [])
        XCTAssertEqual(result.first?.errorCode, .keywordIgnored)
        XCTAssertGreaterThanOrEqual(result.first?.sampleCount ?? 0, 5)
    }

    func testInsufficientSampleCountYieldsEmpty() {
        let records = (0..<3).map { index in
            QuestionRecord.fixture(errorCode: .keywordIgnored, headline: "少样本 \(index)")
        }
        let result = WeaknessAnalyzer().rank(records: records, events: [])
        XCTAssertTrue(result.isEmpty)
    }
}
