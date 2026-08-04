import XCTest
@testable import ExamMistakeAnalyzer

/// 金标集冻结测试：三套样本集必须先存在并通过解码契约，
/// 后续所有质量门禁（长度、重复、忠实性、来源证据、申论定位）都以此为准。
final class QualityFixtureTests: XCTestCase {

    func testAnalysisGoldenSetHasThirtyLayeredSamples() throws {
        let samples: [AnalysisQualitySample] = try FixtureLoader.decode("analysis-goldens")
        XCTAssertEqual(samples.count, 30)
        XCTAssertTrue(samples.contains { $0.missingInputs.contains("userReason") })
        XCTAssertTrue(samples.contains { $0.hasOCRNoise })
    }

    func testSourceTraceGoldenSetCoversUnverifiableCases() throws {
        let samples: [SourceTraceQualitySample] = try FixtureLoader.decode("source-trace-goldens")
        XCTAssertGreaterThanOrEqual(samples.count, 300)
        XCTAssertTrue(samples.contains { $0.expectedStatus == .unavailable })
        XCTAssertTrue(samples.contains { $0.expectedEvidence.contains("repost") })
    }

    func testShenlunGoldenSetHasExactExcerptOffsets() throws {
        let samples: [ShenlunQualitySample] = try FixtureLoader.decode("shenlun-goldens")
        XCTAssertEqual(samples.count, 30)
        XCTAssertTrue(samples.allSatisfy { !$0.expectedExcerpts.isEmpty })
    }
}
