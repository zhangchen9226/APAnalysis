import XCTest
@testable import ExamMistakeAnalyzer

struct ShenlunDedupFixture: Decodable {
    struct Pair: Decodable {
        var id: String
        var materials: [ShenlunMaterialDraft]
    }

    var positivePairs: [Pair]
    var negativePairs: [Pair]
}

final class ShenlunMaterialMergerTests: XCTestCase {

    func testParaphrasesShareGroupButKeepTwoSources() {
        let grouped = ShenlunMaterialMerger.assignGroups(.twoSourceParaphrase)
        XCTAssertEqual(Set(grouped.map(\.groupKey)).count, 1)
        XCTAssertEqual(grouped.flatMap(\.sourceRecords).count, 2)
    }

    func testSimilarCasesWithDifferentNumbersDoNotMerge() {
        XCTAssertEqual(
            Set(ShenlunMaterialMerger.assignGroups(.differentNumbers).map(\.groupKey)).count,
            2
        )
    }

    func testAllLabeledPositivePairsGroup() throws {
        let fixture: ShenlunDedupFixture = try FixtureLoader.decode("shenlun-dedup-cases")
        XCTAssertGreaterThanOrEqual(fixture.positivePairs.count, 30)
        for pair in fixture.positivePairs {
            let grouped = ShenlunMaterialMerger.assignGroups(pair.materials)
            XCTAssertEqual(Set(grouped.map(\.groupKey)).count, 1, pair.id)
            XCTAssertEqual(grouped.flatMap(\.sourceRecords).count, pair.materials.count, pair.id)
        }
    }

    func testAllLabeledNegativePairsStaySeparate() throws {
        let fixture: ShenlunDedupFixture = try FixtureLoader.decode("shenlun-dedup-cases")
        XCTAssertGreaterThanOrEqual(fixture.negativePairs.count, 30)
        for pair in fixture.negativePairs {
            let grouped = ShenlunMaterialMerger.assignGroups(pair.materials)
            XCTAssertEqual(Set(grouped.map(\.groupKey)).count, 2, pair.id)
        }
    }
}

// MARK: - 测试夹具

extension Array where Element == ShenlunMaterialDraft {
    static var twoSourceParaphrase: [ShenlunMaterialDraft] {
        [
            ShenlunMaterialDraft(
                title: "素材A",
                text: "推进基层治理需要精准回应群众需求",
                category: .countermeasure,
                themeIDs: ["基层治理"],
                role: .countermeasure,
                position: .argument,
                usageInstruction: "合成用法",
                sourceExcerpt: "推进基层治理需要精准回应群众需求",
                paragraphIndex: 0,
                semanticKey: "基层治理:countermeasure:需求导向",
                priority: 2
            ),
            ShenlunMaterialDraft(
                title: "素材B",
                text: "推进基层治理需要精准回应群众诉求",
                category: .countermeasure,
                themeIDs: ["基层治理"],
                role: .countermeasure,
                position: .argument,
                usageInstruction: "合成用法",
                sourceExcerpt: "推进基层治理需要精准回应群众诉求",
                paragraphIndex: 1,
                semanticKey: "基层治理:countermeasure:需求导向",
                priority: 2
            ),
        ]
    }

    static var differentNumbers: [ShenlunMaterialDraft] {
        [
            ShenlunMaterialDraft(
                title: "素材A",
                text: "试点地区效率提升10个百分点",
                category: .example,
                themeIDs: ["基层治理"],
                role: .example,
                position: .argument,
                usageInstruction: "合成用法",
                sourceExcerpt: "试点地区效率提升10个百分点",
                paragraphIndex: 0,
                semanticKey: "基层治理:example:效率",
                priority: 2
            ),
            ShenlunMaterialDraft(
                title: "素材B",
                text: "试点地区效率提升12个百分点",
                category: .example,
                themeIDs: ["基层治理"],
                role: .example,
                position: .argument,
                usageInstruction: "合成用法",
                sourceExcerpt: "试点地区效率提升12个百分点",
                paragraphIndex: 1,
                semanticKey: "基层治理:example:效率",
                priority: 2
            ),
        ]
    }
}
