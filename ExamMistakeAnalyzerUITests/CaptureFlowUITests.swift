import XCTest

final class CaptureFlowUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCaptureShowsOneTitleAndExplicitPreviousNextControls() {
        #if os(macOS)
        throw XCTSkip("录题向导 UI 测试仅在 iOS 模拟器运行")
        #else
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-captureFixture", "mixed"]
        app.launch()
        app.buttons["today.quickCapture"].tap()
        XCTAssertEqual(app.staticTexts.matching(identifier: "capture.title").count, 1)
        XCTAssertTrue(app.buttons["capture.previous"].exists)
        XCTAssertTrue(app.buttons["capture.next"].exists)
        #endif
    }

    func testValidDraftsCanSaveWhileInvalidDraftRemainsEditable() {
        #if os(macOS)
        throw XCTSkip("录题向导 UI 测试仅在 iOS 模拟器运行")
        #else
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-captureFixture", "mixed"]
        app.launch()
        app.buttons["today.quickCapture"].tap()
        app.buttons["capture.saveStep"].tap()
        XCTAssertEqual(app.staticTexts["capture.validCount"].label, "2")
        app.switches["capture.analyzeAfterSave"].tap()
        app.buttons["capture.saveValid"].tap()
        XCTAssertTrue(app.staticTexts["capture.savedConfirmation"].waitForExistence(timeout: 3))
        #endif
    }
}
