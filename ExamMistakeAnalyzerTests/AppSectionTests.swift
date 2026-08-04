import XCTest
@testable import ExamMistakeAnalyzer

final class AppSectionTests: XCTestCase {

    func testFiveSectionsHaveUniqueTitlesAndIcons() {
        XCTAssertEqual(AppSection.allCases.count, 5)
        XCTAssertEqual(Set(AppSection.allCases.map(\.title)).count, 5)
        XCTAssertEqual(Set(AppSection.allCases.map(\.systemImage)).count, 5)
    }

    func testSectionTitlesMatchProductCopy() {
        XCTAssertEqual(AppSection.today.title, "今日")
        XCTAssertEqual(AppSection.questions.title, "错题")
        XCTAssertEqual(AppSection.training.title, "训练")
        XCTAssertEqual(AppSection.materials.title, "素材")
        XCTAssertEqual(AppSection.profile.title, "我的")
    }
}
