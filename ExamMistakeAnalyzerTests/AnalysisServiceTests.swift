import XCTest
@testable import ExamMistakeAnalyzer

final class AnalysisServiceTests: XCTestCase {

    func testValidFirstResponseReturnsValidOutcome() async throws {
        let stub = AnalysisClientStub(
            first: .fixtureValid(),
            repair: .fixtureValid()
        )
        let outcome = try await AnalysisService(client: stub).analyze(input: .serviceFixture())
        guard case .valid(let analysis, let metadata) = outcome else {
            return XCTFail("期望 valid，实际 \(outcome)")
        }
        XCTAssertEqual(analysis, .serviceFixture())
        XCTAssertEqual(metadata.requestID, "req-1")
        XCTAssertEqual(stub.repairCount, 0)
    }

    func testFencedJSONIsAcceptedWithoutRepair() async throws {
        let fenced = "```json\n" + DeepSeekAnalysisResponse.validAnalysisJSON + "\n```"
        let stub = AnalysisClientStub(
            first: .fixtureValid(content: fenced),
            repair: .fixtureValid()
        )
        let outcome = try await AnalysisService(client: stub).analyze(input: .serviceFixture())
        guard case .valid = outcome else {
            return XCTFail("期望 valid")
        }
        XCTAssertEqual(stub.repairCount, 0)
    }

    func testTruncatedFirstResponseTriggersExactlyOneRepair() async throws {
        let stub = AnalysisClientStub(
            first: .fixtureValid(content: "{\"schemaVersion\":2"),
            repair: .fixtureValid()
        )
        let outcome = try await AnalysisService(client: stub).analyze(input: .serviceFixture())
        guard case .valid = outcome else {
            return XCTFail("修复后应 valid")
        }
        XCTAssertEqual(stub.coreRequestCount, 1)
        XCTAssertEqual(stub.repairCount, 1)
        XCTAssertEqual(stub.lastValidationErrors, [.invalidJSON])
    }

    func testFinishReasonLengthTriggersRepair() async throws {
        let stub = AnalysisClientStub(
            first: .fixtureValid(finishReason: "length"),
            repair: .fixtureValid()
        )
        let outcome = try await AnalysisService(client: stub).analyze(input: .serviceFixture())
        guard case .valid = outcome else {
            return XCTFail("修复后应 valid")
        }
        XCTAssertEqual(stub.repairCount, 1)
    }

    func testOverlongFirstResponseCarriesValidationErrorsIntoRepair() async throws {
        let overlong = DeepSeekAnalysisResponse.validAnalysisJSON
            .replacingOccurrences(of: "未抓住转折后的结论句", with: String(repeating: "长", count: 37))
        let stub = AnalysisClientStub(
            first: .fixtureValid(content: overlong),
            repair: .fixtureValid()
        )
        let outcome = try await AnalysisService(client: stub).analyze(input: .serviceFixture())
        guard case .valid = outcome else {
            return XCTFail("修复后应 valid")
        }
        XCTAssertEqual(stub.repairCount, 1)
        XCTAssertTrue(stub.lastValidationErrors.contains(.headlineTooLong))
    }

    func testDegradedAfterRepairAlsoFails() async throws {
        let stub = AnalysisClientStub(
            first: .fixtureValid(content: "{}"),
            repair: .fixtureValid(content: "{}")
        )
        let outcome = try await AnalysisService(client: stub).analyze(input: .serviceFixture())
        guard case .degraded(let errors, let metadata) = outcome else {
            return XCTFail("期望 degraded，实际 \(outcome)")
        }
        XCTAssertEqual(errors, [.invalidJSON])
        XCTAssertEqual(metadata.requestID, "req-1")
    }

    func testCrossSectionDuplicateIsNormalizedBeforeValid() async throws {
        let duplicated = """
        {"schemaVersion":2,"diagnosis":{"errorCode":"关键词忽略","thinkingCode":"evidenceSkipped","headline":"漏读了转折词后的重点","evidence":["题干用“但”转折后，重点在后半段"],"confidence":0.8,"missingInputs":[]},"contrast":{"userChoice":"A","correctChoice":"B","decisiveDifference":"关键在于后半段"},"solution":{"key":"圈出转折词再作答","steps":[]},"actions":[],"knowledgeTags":["转折关系"],"trap":"题干用「但」转折后，重点在后半段","optionNotes":[]}
        """
        let stub = AnalysisClientStub(
            first: .fixtureValid(content: duplicated),
            repair: .fixtureValid()
        )
        let outcome = try await AnalysisService(client: stub).analyze(input: .serviceFixture())
        guard case .valid(let analysis, _) = outcome else {
            return XCTFail("期望 valid")
        }
        XCTAssertEqual(stub.repairCount, 0)
        XCTAssertEqual(analysis.diagnosis.evidence.count, 1)
        XCTAssertTrue(analysis.trap.whitespaceTrimmed.isEmpty)
        XCTAssertEqual(analysis.allSentences.filter { $0.contains("转折后") }.count, 1)
    }

    func testLoadDetailsMergesOnlyFilledFields() async throws {
        let detailsJSON = """
        {"schemaVersion":2,"diagnosis":{"errorCode":"关键词忽略","thinkingCode":"evidenceSkipped","headline":"未抓住转折后的结论句","evidence":["题干用“但”转向后半段"],"confidence":0.8,"missingInputs":[]},"contrast":{"userChoice":"A","correctChoice":"B","decisiveDifference":"题干用“但”转向后半段"},"solution":{"key":"先圈转折词，再读结论句","steps":["第一步：定位转折词","第二步：对比结论句"]},"actions":[],"knowledgeTags":["转折关系"],"trap":"","optionNotes":[{"option":"A","verdict":"wrong","reason":"A 只是铺垫"}]}
        """
        let stub = AnalysisClientStub(
            first: .fixtureValid(content: detailsJSON),
            repair: .fixtureValid()
        )
        let outcome = try await AnalysisService(client: stub)
            .loadDetails(input: .serviceFixture(), core: .serviceFixture())
        guard case .valid(let merged, _) = outcome else {
            return XCTFail("期望 valid")
        }
        XCTAssertEqual(merged.solution.steps, ["第一步：定位转折词", "第二步：对比结论句"])
        XCTAssertEqual(merged.optionNotes.count, 1)
        XCTAssertEqual(stub.detailsRequestCount, 1)
    }

    func testCancellationNeverProducesValidOrDegradedOutcome() async {
        let stub = AnalysisClientStub(
            first: .fixtureValid(),
            repair: .fixtureValid(),
            delayNanoseconds: 200_000_000
        )
        let service = AnalysisService(client: stub)
        let task = Task { () -> AnalysisOutcome? in
            try? await service.analyze(input: .serviceFixture())
        }
        try? await Task.sleep(nanoseconds: 50_000_000)
        task.cancel()
        let outcome = await task.value
        XCTAssertNil(outcome, "取消后不得产生 valid/degraded 结果")
    }
}

// MARK: - 客户端桩

final class AnalysisClientStub: AnalysisV2Client {
    var firstResponse: DeepSeekAnalysisResponse
    var repairResponse: DeepSeekAnalysisResponse
    var delayNanoseconds: UInt64

    private(set) var coreRequestCount = 0
    private(set) var detailsRequestCount = 0
    private(set) var repairCount = 0
    private(set) var lastInvalid: String?
    private(set) var lastValidationErrors: [AnalysisValidationError] = []

    init(
        first: DeepSeekAnalysisResponse,
        repair: DeepSeekAnalysisResponse,
        delayNanoseconds: UInt64 = 0
    ) {
        self.firstResponse = first
        self.repairResponse = repair
        self.delayNanoseconds = delayNanoseconds
    }

    func requestAnalysisV2(input: AnalysisInput, mode: AnalysisRequestMode) async throws -> DeepSeekAnalysisResponse {
        if delayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: delayNanoseconds)
        }
        coreRequestCount += 1
        return firstResponse
    }

    func requestDetails(input: AnalysisInput, core: AIAnalysisV2) async throws -> DeepSeekAnalysisResponse {
        detailsRequestCount += 1
        return firstResponse
    }

    func repairAnalysisV2(
        input: AnalysisInput,
        invalid: String,
        validationErrors: [AnalysisValidationError]
    ) async throws -> DeepSeekAnalysisResponse {
        repairCount += 1
        lastInvalid = invalid
        lastValidationErrors = validationErrors
        return repairResponse
    }
}

// MARK: - 测试夹具

extension DeepSeekAnalysisResponse {
    static let validAnalysisJSON = """
    {"schemaVersion":2,"diagnosis":{"errorCode":"关键词忽略","thinkingCode":"evidenceSkipped","headline":"未抓住转折后的结论句","evidence":["题干用“但”转向后半段"],"confidence":0.8,"missingInputs":[]},"contrast":{"userChoice":"A","correctChoice":"B","decisiveDifference":"题干用“但”转向后半段"},"solution":{"key":"先圈转折词，再读结论句","steps":[]},"actions":[],"knowledgeTags":["转折关系"],"trap":"转折后的内容才是作者观点","optionNotes":[]}
    """

    static func fixtureValid(
        content: String = validAnalysisJSON,
        finishReason: String = "stop",
        requestID: String = "req-1"
    ) -> DeepSeekAnalysisResponse {
        DeepSeekAnalysisResponse(
            content: content,
            metadata: AnalysisRequestMetadata(
                finishReason: finishReason,
                promptTokens: 100,
                completionTokens: 200,
                requestID: requestID,
                latencyMilliseconds: 42
            )
        )
    }
}

extension AnalysisInput {
    static func serviceFixture(
        options: [String] = ["A", "B", "C", "D"],
        userAnswer: String = "A",
        correctAnswer: String = "B",
        userReason: String = "我漏看了转折词"
    ) -> AnalysisInput {
        AnalysisInput(
            questionType: .yuyan,
            stem: "（合成题）基层工作千头万绪，____，只要坚持群众路线就能找到方法。",
            options: options,
            correctAnswer: correctAnswer,
            userAnswer: userAnswer,
            userReason: userReason
        )
    }
}

extension AIAnalysisV2 {
    static func serviceFixture() -> AIAnalysisV2 {
        AIAnalysisV2(
            diagnosis: AnalysisDiagnosis(
                errorCode: .keywordIgnored,
                thinkingCode: .evidenceSkipped,
                headline: "未抓住转折后的结论句",
                evidence: ["题干用“但”转向后半段"],
                confidence: 0.8,
                missingInputs: []
            ),
            contrast: AnswerContrast(
                userChoice: "A",
                correctChoice: "B",
                decisiveDifference: "题干用“但”转向后半段"
            ),
            solution: AnalysisSolution(key: "先圈转折词，再读结论句", steps: []),
            actions: [],
            knowledgeTags: ["转折关系"],
            trap: "转折后的内容才是作者观点",
            optionNotes: []
        )
    }
}
