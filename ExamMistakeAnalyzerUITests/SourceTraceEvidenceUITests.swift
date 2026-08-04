import XCTest

final class SourceTraceEvidenceUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSettingsShowsSourceTraceServiceSection() {
        #if os(macOS)
        throw XCTSkip("溯源 UI 测试仅在 iOS 模拟器运行")
        #else
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()

        app.tabBars.buttons["我的"].tap()
        app.buttons["设置"].tap()

        XCTAssertTrue(app.textFields["sourceTrace.serviceBaseURL"].waitForExistence(timeout: 5))
        #endif
    }
}
