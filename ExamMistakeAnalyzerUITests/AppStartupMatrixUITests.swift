import XCTest

final class AppStartupMatrixUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testAllFlagCombinationsStartWithoutUnexpectedPages() {
        #if os(macOS)
        throw XCTSkip("启动矩阵 UI 测试仅在 iOS 模拟器运行")
        #else
        let combos: [[String]] = [
            [],
            ["-featureFlags.analysisV2", "YES"],
            ["-featureFlags.captureFlowV2", "YES"],
            ["-featureFlags.sourceTraceShadowMode", "YES"],
            ["-featureFlags.shenlunV2", "YES"],
            ["-featureFlags.learningLoopV2", "YES"],
            [
                "-featureFlags.analysisV2", "YES",
                "-featureFlags.captureFlowV2", "YES",
                "-featureFlags.shenlunV2", "YES",
                "-featureFlags.learningLoopV2", "YES",
            ],
        ]
        for arguments in combos {
            let app = XCUIApplication()
            app.launchArguments = ["-uiTesting"] + arguments
            app.launch()
            XCTAssertTrue(app.tabBars.buttons["今日"].waitForExistence(timeout: 8))
            XCTAssertEqual(app.tabBars.buttons.count, 5)
            app.terminate()
        }
        #endif
    }
}
