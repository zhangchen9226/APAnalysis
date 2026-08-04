import XCTest
@testable import ExamMistakeAnalyzer

@MainActor
final class QuestionDetailAnalysisV2Tests: XCTestCase {

    func testCoreBecomesVisibleBeforeDetailsRequestCompletes() async {
        let vm = QuestionDetailViewModel(analysisService: .coreFastDetailsSuspended)
        await vm.reanalyze(record: .fixture)
        XCTAssertEqual(vm.analysisState, .coreReady)
        XCTAssertEqual(
            Array(vm.visibleSections.prefix(4)),
            [.diagnosis, .evidence, .action, .contrast]
        )
    }

    func testDetailsAreCollapsedByDefault() {
        let vm = QuestionDetailViewModel.fixtureWithV2
        XCTAssertFalse(vm.isExpanded(.solution))
        XCTAssertFalse(vm.isExpanded(.otherOptions))
    }

    func testToggleExpandsAndCollapsesSolutionSection() {
        let vm = QuestionDetailViewModel.fixtureWithV2
        vm.toggle(.solution)
        XCTAssertTrue(vm.isExpanded(.solution))
        vm.toggle(.solution)
        XCTAssertFalse(vm.isExpanded(.solution))
    }
}

// MARK: - 测试夹具

extension QuestionRecord {
    static var fixture: QuestionRecord {
        QuestionRecord(
            questionStem: "（合成题）基层工作千头万绪，____，只要坚持群众路线就能找到方法。",
            optionA: "精准",
            optionB: "精细",
            optionC: "精确",
            optionD: "精密",
            correctAnswer: "B",
            userAnswer: "A",
            userReason: "我漏看了转折词",
            questionType: QuestionType.yuyan.rawValue
        )
    }
}

extension QuestionDetailViewModel {
    static var fixtureWithV2: QuestionDetailViewModel {
        QuestionDetailViewModel(
            analysisService: .coreFastDetailsSuspended,
            initialAnalysis: .fixture,
            initialAnalysisState: .complete
        )
    }
}

extension AnalysisService {
    /// 核心立即返回、详情永久挂起的测试服务。
    static var coreFastDetailsSuspended: AnalysisService {
        AnalysisService(client: CoreFastDetailsSuspendedClient())
    }
}

private final class CoreFastDetailsSuspendedClient: AnalysisV2Client {
    func requestAnalysisV2(input: AnalysisInput, mode: AnalysisRequestMode) async throws -> DeepSeekAnalysisResponse {
        let data = try JSONEncoder().encode(AIAnalysisV2.fixture)
        return DeepSeekAnalysisResponse(
            content: String(decoding: data, as: UTF8.self),
            metadata: .fixture
        )
    }

    func requestDetails(input: AnalysisInput, core: AIAnalysisV2) async throws -> DeepSeekAnalysisResponse {
        try await Task.sleep(nanoseconds: 3_600_000_000_000)
        return DeepSeekAnalysisResponse(content: "{}", metadata: .fixture)
    }

    func repairAnalysisV2(
        input: AnalysisInput,
        invalid: String,
        validationErrors: [AnalysisValidationError]
    ) async throws -> DeepSeekAnalysisResponse {
        DeepSeekAnalysisResponse(content: "{}", metadata: .fixture)
    }
}
