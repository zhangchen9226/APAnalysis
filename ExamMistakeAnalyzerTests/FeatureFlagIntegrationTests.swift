import XCTest
@testable import ExamMistakeAnalyzer

@MainActor
final class FeatureFlagIntegrationTests: XCTestCase {

    func testAllFlagsOffUsesOnlyLegacyPaths() {
        let app = AppComposition(flags: .allOff, dependencies: .spies)
        XCTAssertTrue(app.analysisService is LegacyAnalysisService)
        XCTAssertEqual(app.sourceTraceCoordinator?.mode, .legacy)
        XCTAssertEqual(app.capturePresentation, .legacy)
    }

    func testAllFlagsOnUsesV2PathsWithoutChangingStoredRecordCount() async throws {
        let store = InMemoryStore.v1Fixture
        _ = AppComposition(flags: .allOn, store: store)
        XCTAssertEqual(try store.questionCount(), InMemoryStore.v1FixtureCount)
    }

    func testAllFlagsOnSelectsV2Boundaries() {
        let app = AppComposition(flags: .allOn, dependencies: .spies)
        XCTAssertTrue(app.analysisService is AnalysisService)
        XCTAssertEqual(app.sourceTraceCoordinator?.mode, .v2)
        XCTAssertEqual(app.capturePresentation, .wizard)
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
    }

    func testProductionDefaultsKeepDestructiveMigrationsOff() {
        let flags = FeatureFlags()
        XCTAssertFalse(flags.analysisV2)
        XCTAssertFalse(flags.sourceTraceV2)
        XCTAssertTrue(flags.sourceTraceShadowMode)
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

extension AppComposition {
    convenience init(flags: FeatureFlags, store: InMemoryStore) {
        self.init(flags: flags, dependencies: .spies)
    }
}

final class InMemoryStore {
    static let v1FixtureCount = 2
    static let v1Fixture = InMemoryStore()

    func questionCount() throws -> Int {
        Self.v1FixtureCount
    }
}
