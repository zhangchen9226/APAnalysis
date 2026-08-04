import XCTest
import SwiftData
@testable import ExamMistakeAnalyzer

@MainActor
final class ShenlunLegacyMigrationTests: XCTestCase {

    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(
            for: [ShenlunArticleAnalysisRecord.self],
            configurations: config
        )
    }

    func testMigrationCreatesLegacyNeedsReanalysisRecordsWithoutFakeLocations() throws {
        let defaults = UserDefaults.empty
        defaults.set(
            ["https://a.example/1", "https://a.example/2"],
            forKey: "shenlun_analyzed_article_urls"
        )
        let context = ModelContext(try makeContainer())
        let service = ShenlunLegacyMigrationService(defaults: defaults, context: context)

        let migrated = try service.migrateIfNeeded()
        XCTAssertTrue(migrated)
        let records = try context.fetch(FetchDescriptor<ShenlunArticleAnalysisRecord>())
        XCTAssertEqual(records.count, 2)
        XCTAssertTrue(records.allSatisfy { $0.stateRaw == "legacyNeedsReanalysis" })
        XCTAssertTrue(records.allSatisfy { $0.pipelineVersion == "legacy" })

        // 旧键保留（后续版本再删除），无伪造段落/范围字段
        XCTAssertNotNil(defaults.stringArray(forKey: "shenlun_analyzed_article_urls"))
        XCTAssertNotNil(defaults.data(forKey: "shenlun_material_analysis"))
    }

    func testSecondRunIsNoOp() throws {
        let defaults = UserDefaults.empty
        defaults.set(["https://a.example/1"], forKey: "shenlun_analyzed_article_urls")
        let context = ModelContext(try makeContainer())
        let service = ShenlunLegacyMigrationService(defaults: defaults, context: context)

        XCTAssertTrue(try service.migrateIfNeeded())
        XCTAssertFalse(try service.migrateIfNeeded())
        XCTAssertEqual(
            try context.fetchCount(FetchDescriptor<ShenlunArticleAnalysisRecord>()),
            1
        )
    }

    func testMigrationKeepsLegacyKeysUntouched() throws {
        let defaults = UserDefaults.empty
        let legacyData = try JSONEncoder().encode(ShenlunMaterialAnalysis())
        defaults.set(["https://a.example/1"], forKey: "shenlun_analyzed_article_urls")
        defaults.set(legacyData, forKey: "shenlun_material_analysis")

        let context = ModelContext(try makeContainer())
        _ = try ShenlunLegacyMigrationService(defaults: defaults, context: context).migrateIfNeeded()

        XCTAssertEqual(
            defaults.stringArray(forKey: "shenlun_analyzed_article_urls"),
            ["https://a.example/1"]
        )
        XCTAssertEqual(defaults.data(forKey: "shenlun_material_analysis"), legacyData)
    }
}
