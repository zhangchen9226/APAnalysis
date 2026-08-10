import XCTest
import SwiftData
@testable import ExamMistakeAnalyzer

@MainActor
final class QuestionDetailSourceTraceTests: XCTestCase {
    private var container: ModelContainer!

    private func storage() throws -> StorageService {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        container = try ModelContainer(for: QuestionRecord.self, configurations: configuration)
        return StorageService(context: container.mainContext)
    }

    override func tearDown() {
        container = nil
        super.tearDown()
    }

    private func clozeRecord() -> QuestionRecord {
        QuestionRecord(
            questionStem: "依次填入画横线部分最恰当的一项：基层治理要深入一线倾听群众声音，才能让公共服务更加精准有效。____",
            optionA: "精准",
            optionB: "精细",
            optionC: "精确",
            optionD: "精密"
        )
    }

    func testRetracePersistsSuccessfulResult() async throws {
        let expected = SourceTraceResult(
            status: .confirmed,
            sourceTitle: "首发文章",
            sourceURL: "https://example.com/original",
            checkedAt: .now
        )
        let vm = QuestionDetailViewModel(
            hasSearchConfiguration: { _ in true },
            traceSource: { _, _, _, _, _ in expected }
        )
        let record = clozeRecord()
        let storage = try storage()
        storage.insert(record)

        await vm.retrace(record: record, settings: AppSettings(), storage: storage)

        XCTAssertEqual(record.sourceTraceResult, expected)
        XCTAssertNil(vm.errorMessage)
        XCTAssertFalse(vm.isTracingSource)
    }

    func testRetraceFailurePreservesPreviousResult() async throws {
        struct TraceFailure: LocalizedError {
            var errorDescription: String? { "网络错误" }
        }
        let previous = SourceTraceResult(
            status: .unconfirmed,
            confidence: 0.4,
            evidence: "此前只找到转载页",
            checkedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let vm = QuestionDetailViewModel(
            hasSearchConfiguration: { _ in true },
            traceSource: { _, _, _, _, _ in throw TraceFailure() }
        )
        let record = clozeRecord()
        record.applySourceTrace(previous)

        await vm.retrace(record: record, settings: AppSettings(), storage: try storage())

        XCTAssertEqual(record.sourceTraceResult, previous)
        XCTAssertEqual(vm.errorMessage, "网络错误")
        XCTAssertFalse(vm.isTracingSource)
    }

    func testRetraceWithoutSearchKeyDoesNotMutateRecord() async throws {
        let record = clozeRecord()
        let previous = record.sourceTraceResult
        let vm = QuestionDetailViewModel(
            hasSearchConfiguration: { _ in false },
            traceSource: { _, _, _, _, _ in
                XCTFail("Should not trace without configuration")
                return SourceTraceResult(status: .confirmed)
            }
        )

        await vm.retrace(record: record, settings: AppSettings(), storage: try storage())

        XCTAssertEqual(record.sourceTraceResult, previous)
        XCTAssertTrue(vm.errorMessage?.contains("百度搜索 API Key") == true)
    }

    func testLegacyLanguageQuestionWithoutTraceOffersAndStartsManualTrace() async throws {
        var receivedSubtype: QuestionSubtype?
        let expected = SourceTraceResult(
            status: .confirmed,
            sourceTitle: "旧题原文",
            sourceURL: "https://example.com/legacy",
            checkedAt: .now
        )
        let vm = QuestionDetailViewModel(
            hasSearchConfiguration: { _ in true },
            traceSource: { _, _, subtype, _, _ in
                receivedSubtype = subtype
                return expected
            }
        )
        let record = QuestionRecord(
            questionStem: "依次填入下列文段中最恰当的一项，基层治理需要倾听群众声音才能提升公共服务质量。",
            optionA: "精准",
            optionB: "精细",
            optionC: "精确",
            optionD: "精密",
            questionType: QuestionType.yuyan.rawValue
        )

        XCTAssertTrue(vm.shouldOfferSourceTrace(for: record))
        await vm.retrace(record: record, settings: AppSettings(), storage: try storage())

        XCTAssertEqual(receivedSubtype, .cloze)
        XCTAssertEqual(record.sourceTraceResult, expected)
    }
}
