import XCTest

final class ThemeAccessibilityUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSettingsShowsThemePreferenceControls() {
        #if os(macOS)
        throw XCTSkip("主题 UI 测试仅在 iOS 模拟器运行")
        #else
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()

        app.tabBars.buttons["我的"].tap()
        app.buttons["设置"].tap()

        let picker = app.segmentedControls["appearance.picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertTrue(picker.buttons["明亮"].exists)
        XCTAssertTrue(picker.buttons["跟随系统"].exists)
        XCTAssertTrue(picker.buttons["柔和暗色"].exists)
        #endif
    }
}
