import XCTest
@testable import ExamMistakeAnalyzer

final class AppThemeTests: XCTestCase {

    func testFreshInstallDefaultsToLight() {
        let settings = AppSettings(defaults: .empty, keychain: KeychainStub())
        XCTAssertEqual(settings.themePreference, .light)
    }

    func testSoftDarkNeverUsesPureBlackOrPureWhite() {
        let tokens = AppThemeTokens.softDark
        XCTAssertNotEqual(tokens.backgroundHex, "#000000")
        XCTAssertNotEqual(tokens.primaryTextHex, "#FFFFFF")
    }

    func testThemeContrastMeetsWCAGAA() {
        for tokens in [AppThemeTokens.light, .softDark] {
            XCTAssertGreaterThanOrEqual(
                tokens.primaryText.contrastRatio(with: tokens.background),
                4.5
            )
            XCTAssertGreaterThanOrEqual(
                tokens.secondaryText.contrastRatio(with: tokens.surface),
                4.5
            )
            XCTAssertGreaterThanOrEqual(
                tokens.divider.contrastRatio(with: tokens.surface),
                3.0
            )
        }
    }

    func testThemePreferencePersistsAcrossReload() {
        let defaults = UserDefaults.empty
        let keychain = KeychainStub()
        let settings = AppSettings(defaults: defaults, keychain: keychain)
        settings.themePreference = .softDark

        let reloaded = AppSettings(defaults: defaults, keychain: KeychainStub())
        XCTAssertEqual(reloaded.themePreference, .softDark)
    }

    func testSystemPreferenceMapsToTokens() {
        XCTAssertEqual(AppThemeTokens.tokens(for: .system, systemDark: true), .softDark)
        XCTAssertEqual(AppThemeTokens.tokens(for: .system, systemDark: false), .light)
    }
}
