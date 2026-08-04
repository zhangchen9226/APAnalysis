import XCTest
@testable import ExamMistakeAnalyzer

final class PoliticalTheoryStoreTests: XCTestCase {

    func testCatalogEntriesHaveUniqueIDsSourcesDatesAndValidAnswers() throws {
        let catalog = try PoliticalTheoryStore.decodeFixture("political-theory-valid")
        XCTAssertEqual(Set(catalog.items.map(\.id)).count, catalog.items.count)
        XCTAssertTrue(catalog.items.allSatisfy {
            !$0.publisher.isEmpty && $0.sourceURL.scheme == "https"
        })
        XCTAssertTrue(catalog.questions.allSatisfy {
            $0.options.indices.contains($0.correctIndex)
        })
    }

    func testValidFixturePassesValidation() throws {
        let catalog = try PoliticalTheoryStore.decodeFixture("political-theory-valid")
        XCTAssertTrue(PoliticalTheoryStore.isValid(catalog))
    }

    func testValidationRejectsDuplicateIDsAndInvalidAnswers() throws {
        var catalog = try PoliticalTheoryStore.decodeFixture("political-theory-valid")
        catalog.items.append(catalog.items[0])
        catalog.questions[0].correctIndex = 99
        let errors = PoliticalTheoryStore.validate(catalog)
        XCTAssertTrue(errors.contains(.duplicateIDs))
        XCTAssertTrue(errors.contains(.invalidAnswer("ptq-01")))
    }

    func testValidationRejectsMissingSources() throws {
        var catalog = try PoliticalTheoryStore.decodeFixture("political-theory-valid")
        catalog.items[0].publisher = ""
        XCTAssertTrue(PoliticalTheoryStore.validate(catalog).contains(.missingSource))
    }

    func testBundledCatalogExistsAndIsValid() {
        guard let catalog = PoliticalTheoryStore.loadBundled() else {
            XCTFail("未找到 bundled political_theory_v1.json")
            return
        }
        XCTAssertTrue(PoliticalTheoryStore.isValid(catalog))
    }
}

extension PoliticalTheoryStore {
    static func decodeFixture(_ name: String) throws -> PoliticalTheoryCatalog {
        try FixtureLoader.decode(name)
    }
}
