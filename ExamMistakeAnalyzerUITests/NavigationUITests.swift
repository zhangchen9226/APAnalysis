import XCTest

final class NavigationUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testFiveTabsAreDirectlyVisibleWithoutMoreTab() {
        #if os(macOS)
        throw XCTSkip("UI 导航测试仅在 iOS 模拟器运行")
        #else
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["今日"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.tabBars.buttons["错题"].exists)
        XCTAssertTrue(app.tabBars.buttons["训练"].exists)
        XCTAssertTrue(app.tabBars.buttons["素材"].exists)
        XCTAssertTrue(app.tabBars.buttons["我的"].exists)
        XCTAssertFalse(app.tabBars.buttons["更多"].exists)
        #endif
    }
}
