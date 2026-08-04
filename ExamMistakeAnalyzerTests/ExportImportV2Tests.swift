import XCTest
import SwiftData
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

    func testShenlunBackupRoundTripWithoutArticleBodies() throws {
        let article = ShenlunArticleAnalysisRecord(
            articleURL: "https://example.org/article/1",
            bodyFingerprint: "abc",
            stateRaw: "succeeded"
        )
        let material = ShenlunMaterialRecord(
            sourceURL: "https://example.org/article/1",
            itemText: "推进基层治理需要精准回应群众需求",
            groupKey: "g1",
            isFeatured: true
        )
        let data = try ExportImportService.exportShenlun(
            articles: [article],
            materials: [material]
        )
        let json = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(json.contains("完整文章正文"))

        struct Container: Decodable {
            var articles: [ShenlunArticleDTO]
            var materials: [ShenlunMaterialDTO]
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let container = try decoder.decode(Container.self, from: data)
        XCTAssertEqual(container.articles.count, 1)
        XCTAssertEqual(container.materials.first?.groupKey, "g1")
        XCTAssertEqual(container.materials.first?.toModel().itemText, "推进基层治理需要精准回应群众需求")
    }

    @MainActor
    func testBackupV2RoundTripAllSections() throws {
        let models: [any PersistentModel.Type] = [
            QuestionRecord.self,
            ShenlunArticleAnalysisRecord.self,
            ShenlunMaterialRecord.self,
            ShenlunPracticeRecord.self,
            StudyEventRecord.self,
            ExamPaperReview.self,
        ]
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: models, configurations: config)
        let context = ModelContext(container)
        let storage = StorageService(context: context)
        let exporter = ExportImportService(storage: storage)

        context.insert(QuestionRecord(questionStem: "备份题"))
        context.insert(ShenlunArticleAnalysisRecord(articleURL: "https://a.example/1"))
        context.insert(ShenlunMaterialRecord(itemText: "素材", groupKey: "g1"))
        context.insert(ShenlunPracticeRecord(taskRequirement: "题目要求"))
        context.insert(StudyEventRecord(kind: .review, module: "言语理解"))
        context.insert(ExamPaperReview(
            paperName: "模拟卷",
            moduleEntries: [.init(module: .ziliao, questionCount: 20, correctCount: 15, timeMinutes: 25)],
            totalTimeMinutes: 25
        ))
        try context.save()

        let data = try exporter.exportBackupV2()

        let targetContainer = try ModelContainer(for: models, configurations: config)
        let targetContext = ModelContext(targetContainer)
        let targetStorage = StorageService(context: targetContext)
        let importer = ExportImportService(storage: targetStorage)
        _ = try importer.importBackupV2(data)

        XCTAssertEqual(targetStorage.count(), 1)
        XCTAssertEqual(try targetContext.fetchCount(FetchDescriptor<ShenlunArticleAnalysisRecord>()), 1)
        XCTAssertEqual(try targetContext.fetchCount(FetchDescriptor<ShenlunMaterialRecord>()), 1)
        XCTAssertEqual(try targetContext.fetchCount(FetchDescriptor<ShenlunPracticeRecord>()), 1)
        XCTAssertEqual(try targetContext.fetchCount(FetchDescriptor<StudyEventRecord>()), 1)
        XCTAssertEqual(try targetContext.fetchCount(FetchDescriptor<ExamPaperReview>()), 1)
    }

    @MainActor
    func testBackupV2NeverContainsSecrets() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: [QuestionRecord.self], configurations: config)
        let context = ModelContext(container)
        let storage = StorageService(context: context)
        let exporter = ExportImportService(storage: storage)

        let record = QuestionRecord(aiAnalysis: "RAW_RESPONSE_SENTINEL")
        record.applyAnalysisV2(.fixture, metadata: .fixture)
        context.insert(record)
        try context.save()

        let json = String(decoding: try exporter.exportBackupV2(), as: UTF8.self)
        XCTAssertFalse(json.contains("RAW_RESPONSE_SENTINEL"))
        XCTAssertFalse(json.contains("sk-"))
        XCTAssertFalse(json.contains("完整文章正文"))
        XCTAssertFalse(json.contains("面试音频"))
    }

    @MainActor
    func testCorruptedSectionAbortsImportWithoutPartialInsert() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: [QuestionRecord.self], configurations: config)
        let context = ModelContext(container)
        let storage = StorageService(context: context)
        let exporter = ExportImportService(storage: storage)
        context.insert(QuestionRecord(questionStem: "备份题"))
        try context.save()

        let data = try exporter.exportBackupV2()
        var json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        json["studyEvents"] = "损坏的分区数据"
        let corrupted = try JSONSerialization.data(withJSONObject: json)

        let targetContext = ModelContext(
            try ModelContainer(for: [QuestionRecord.self], configurations: config)
        )
        let importer = ExportImportService(storage: StorageService(context: targetContext))
        XCTAssertThrowsError(try importer.importBackupV2(corrupted))
        XCTAssertEqual(
            try targetContext.fetchCount(FetchDescriptor<QuestionRecord>()),
            0
        )
    }

    @MainActor
    func testLegacyTopLevelArrayImportStillWorks() throws {
        let record = QuestionRecord(questionStem: "旧版导出题")
        let data = try ExportImportService.export([record])

        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: [QuestionRecord.self], configurations: config)
        let context = ModelContext(container)
        let importer = ExportImportService(storage: StorageService(context: context))

        let added = try importer.importBackupV2(data)
        XCTAssertEqual(added, 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<QuestionRecord>()), 1)
    }
}
