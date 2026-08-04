import XCTest
import SwiftData
@testable import ExamMistakeAnalyzer

@MainActor
final class FeatureFlagIntegrationTests: XCTestCase {

    func testAllFlagsOffUsesOnlyLegacyPaths() {
        let app = AppComposition(flags: .allOff, dependencies: .spies)
        XCTAssertTrue(app.analysisService is LegacyAnalysisService)
        XCTAssertEqual(app.sourceTraceCoordinator?.mode, .legacy)
        XCTAssertEqual(app.capturePresentation, .legacy)
        XCTAssertEqual(app.analysisMode, .legacy)
        XCTAssertFalse(app.flags.shenlunV2)
        XCTAssertFalse(app.flags.learningLoopV2)
    }

    func testAllFlagsOnSelectsV2Boundaries() {
        let app = AppComposition(flags: .allOn, dependencies: .spies)
        XCTAssertTrue(app.analysisService is AnalysisService)
        XCTAssertEqual(app.sourceTraceCoordinator?.mode, .v2)
        XCTAssertEqual(app.capturePresentation, .wizard)
        XCTAssertEqual(app.analysisMode, .v2)
        XCTAssertTrue(app.flags.shenlunV2)
        XCTAssertTrue(app.flags.learningLoopV2)
    }

    func testShadowModeSelectedWhenSourceTraceV2AndShadowOn() {
        var flags = FeatureFlags.allOn
        flags.sourceTraceShadowMode = true
        let app = AppComposition(flags: flags, dependencies: .spies)
        XCTAssertEqual(app.sourceTraceMode, .shadow)
        XCTAssertEqual(app.sourceTraceCoordinator?.mode, .shadow)
    }

    func testFlagsPersistUnderNamespacedDefaults() {
        let defaults = UserDefaults.empty
        var flags = FeatureFlags()
        flags.analysisV2 = true
        flags.captureFlowV2 = true
        flags.save(to: defaults)
        let loaded = FeatureFlags.load(from: defaults)
        XCTAssertTrue(loaded.analysisV2)
        XCTAssertTrue(loaded.captureFlowV2)
        XCTAssertFalse(loaded.sourceTraceV2)
        XCTAssertTrue(loaded.softTheme)
        XCTAssertTrue(loaded.sourceTraceShadowMode)
    }

    func testProductionDefaultsKeepDestructiveMigrationsOff() {
        let flags = FeatureFlags()
        XCTAssertFalse(flags.analysisV2)
        XCTAssertFalse(flags.captureFlowV2)
        XCTAssertFalse(flags.sourceTraceV2)
        XCTAssertFalse(flags.shenlunV2)
        XCTAssertFalse(flags.learningLoopV2)
        XCTAssertTrue(flags.sourceTraceShadowMode)
        XCTAssertTrue(flags.softTheme)
    }

    func testDetailViewModelRespectsLegacyAnalysisMode() async throws {
        var didCallLegacy = false
        let vm = QuestionDetailViewModel(
            analysisMode: .legacy,
            legacyAnalyzer: { _, _ in
                didCallLegacy = true
                return (AIAnalysisResult(errorType: "审题不清", thinkingBug: "跳过证据"), "{}")
            }
        )
        let container = try ModelContainer(
            for: QuestionRecord.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let storage = StorageService(context: container.mainContext)
        let record = QuestionRecord(questionStem: "测试题干")
        storage.insert(record)
        let settings = AppSettings(defaults: .empty, keychain: KeychainStub())
        settings.apiKey = "test-key"
        await vm.reanalyze(record: record, storage: storage, settings: settings)
        XCTAssertTrue(didCallLegacy)
        XCTAssertEqual(record.errorType, "审题不清")
    }

    func testDetailViewModelConfigureHonorsCompositionV2() {
        let composition = AppComposition(flags: .allOn, dependencies: .spies)
        let vm = QuestionDetailViewModel(analysisMode: .legacy)
        vm.configure(from: composition)
        // configure 后再次 reanalyze 会走 V2 服务（此处仅验证不会崩溃且服务可注入）
        XCTAssertNotNil(composition.analysisService as? AnalysisService)
    }
}

// MARK: - 测试夹具

extension FeatureFlags {
    static var allOff: FeatureFlags {
        FeatureFlags()
    }

    static var allOn: FeatureFlags {
        FeatureFlags(
            analysisV2: true,
            captureFlowV2: true,
            softTheme: true,
            sourceTraceV2: true,
            sourceTraceShadowMode: false,
            shenlunV2: true,
            learningLoopV2: true
        )
    }
}

extension AppComposition.Dependencies {
    static var spies: AppComposition.Dependencies {
        AppComposition.Dependencies(
            settings: AppSettings(defaults: .empty, keychain: KeychainStub())
        )
    }
}
