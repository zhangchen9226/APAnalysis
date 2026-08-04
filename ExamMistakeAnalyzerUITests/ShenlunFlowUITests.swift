import XCTest

final class ShenlunFlowUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testMaterialsLibraryOpensFromShenlunHub() {
        #if os(macOS)
        throw XCTSkip("申论 UI 测试仅在 iOS 模拟器运行")
        #else
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()

        app.tabBars.buttons["素材"].tap()
        XCTAssertTrue(app.buttons["素材库（V2）"].waitForExistence(timeout: 5))
        app.buttons["素材库（V2）"].tap()
        XCTAssertTrue(app.navigationBars["素材库"].waitForExistence(timeout: 5))
        #endif
    }
}
