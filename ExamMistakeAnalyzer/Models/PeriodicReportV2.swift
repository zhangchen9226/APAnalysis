import Foundation

/// 结构化阶段性复盘报告（替代自由格式 Markdown）。
struct PeriodicReportV2: Codable, Equatable {
    var schemaVersion: Int = 2
    var periodLabel: String
    var sections: [PeriodicReportSection]

    struct PeriodicReportSection: Codable, Equatable, Identifiable {
        /// 稳定指标 ID（overall / weakness / errorPattern / improvement / strategy…），供 UI 测试与埋点复用。
        var id: String
        var title: String
        var bullets: [String]
    }

    /// 每个 section 最多 3 条要点，空 section 移除。
    var normalized: PeriodicReportV2 {
        var copy = self
        copy.sections = sections
            .map {
                PeriodicReportSection(
                    id: $0.id,
                    title: $0.title.whitespaceTrimmed,
                    bullets: Array($0.bullets.prefix(3))
                )
            }
            .filter { !$0.title.isEmpty && !$0.bullets.isEmpty }
        return copy
    }
}
