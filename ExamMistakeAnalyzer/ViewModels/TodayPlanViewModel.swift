import Foundation

/// 今日计划：由证据输入重建，稳定键按日期固定。
@MainActor
final class TodayPlanViewModel: ObservableObject {
    @Published var plan: DailyStudyPlan?
    @Published var availableMinutes: Int {
        didSet { rebuild() }
    }
    @Published var dueCount = 0 {
        didSet { rebuild() }
    }
    @Published var weakness: WeaknessInput = .insufficientData {
        didSet { rebuild() }
    }
    @Published var politicalAvailable = false {
        didSet { rebuild() }
    }
    @Published var shenlunAvailable = false {
        didSet { rebuild() }
    }

    private let builder: DailyPlanBuilder
    private let calendar: Calendar

    init(
        availableMinutes: Int = 45,
        builder: DailyPlanBuilder = .fixture,
        calendar: Calendar = .beijingFixture
    ) {
        self.availableMinutes = availableMinutes
        self.builder = builder
        self.calendar = calendar
        rebuild()
    }

    func updateEvidence(
        dueCount: Int,
        weakness: WeaknessInput,
        politicalAvailable: Bool,
        shenlunAvailable: Bool
    ) {
        self.dueCount = dueCount
        self.weakness = weakness
        self.politicalAvailable = politicalAvailable
        self.shenlunAvailable = shenlunAvailable
    }

    func rebuild(date: Date = .now) {
        plan = builder.build(
            date: date,
            availableMinutes: availableMinutes,
            dueReviews: dueCount > 0 ? (dueCount >= 20 ? .many : .ten) : .none,
            weakness: weakness,
            political: politicalAvailable ? .available : .unavailable,
            shenlun: shenlunAvailable ? .available : .unavailable
        )
    }
}
