import XCTest
@testable import ExamMistakeAnalyzer

@MainActor
final class ShenlunMaterialViewModelTests: XCTestCase {

    func testCombinedFiltersUseIntersection() {
        let vm = ShenlunMaterialViewModel.fixture
        vm.filter = ShenlunMaterialFilter(
            query: "治理",
            categories: [.countermeasure],
            themeIDs: ["grassroots"],
            roles: [.countermeasure],
            positions: [.argument],
            featuredOnly: true
        )
        XCTAssertFalse(vm.visibleGroups.isEmpty)
        XCTAssertTrue(vm.visibleGroups.allSatisfy { $0.matchesAll(vm.filter) })
    }

    func testTogglingFeaturedUpdatesWholeSemanticGroup() async throws {
        let vm = ShenlunMaterialViewModel.fixtureWithTwoSourcesOneGroup
        try await vm.toggleFeatured(groupKey: "group-1")
        XCTAssertTrue(vm.records(in: "group-1").allSatisfy { $0.isFeatured })
    }

    func testClearFilterResetsEverything() {
        let vm = ShenlunMaterialViewModel.fixture
        vm.filter = ShenlunMaterialFilter(
            query: "治理",
            categories: [.countermeasure],
            themeIDs: ["grassroots"],
            roles: [.countermeasure],
            positions: [.argument],
            featuredOnly: true
        )
        vm.filter.clear()
        XCTAssertEqual(vm.filter, ShenlunMaterialFilter())
    }
}

// MARK: - 测试夹具

extension ShenlunMaterialViewModel {
    static var fixture: ShenlunMaterialViewModel {
        ShenlunMaterialViewModel(records: [
            ShenlunMaterialRecord(
                sourceURL: "https://a.example/1",
                categoryRaw: ShenlunMaterialCategory.countermeasure.rawValue,
                themeIDs: ["grassroots"],
                roleRaw: ShenlunArgumentRole.countermeasure.rawValue,
                positionRaw: ShenlunWritingPosition.argument.rawValue,
                itemText: "推进基层治理需要精准回应群众需求",
                groupKey: "group-1",
                isFeatured: true
            ),
            ShenlunMaterialRecord(
                sourceURL: "https://b.example/2",
                categoryRaw: ShenlunMaterialCategory.example.rawValue,
                themeIDs: ["grassroots"],
                roleRaw: ShenlunArgumentRole.example.rawValue,
                positionRaw: ShenlunWritingPosition.general.rawValue,
                itemText: "数字技术正在重塑治理逻辑",
                groupKey: "group-2"
            ),
        ])
    }

    static var fixtureWithTwoSourcesOneGroup: ShenlunMaterialViewModel {
        ShenlunMaterialViewModel(records: [
            ShenlunMaterialRecord(
                sourceURL: "https://a.example/1",
                sourceTitle: "来源甲",
                categoryRaw: ShenlunMaterialCategory.countermeasure.rawValue,
                themeIDs: ["grassroots"],
                roleRaw: ShenlunArgumentRole.countermeasure.rawValue,
                positionRaw: ShenlunWritingPosition.argument.rawValue,
                itemText: "推进基层治理需要精准回应群众需求",
                groupKey: "group-1"
            ),
            ShenlunMaterialRecord(
                sourceURL: "https://b.example/2",
                sourceTitle: "来源乙",
                categoryRaw: ShenlunMaterialCategory.countermeasure.rawValue,
                themeIDs: ["grassroots"],
                roleRaw: ShenlunArgumentRole.countermeasure.rawValue,
                positionRaw: ShenlunWritingPosition.argument.rawValue,
                itemText: "推进基层治理需要精准回应群众诉求",
                groupKey: "group-1"
            ),
        ])
    }
}
