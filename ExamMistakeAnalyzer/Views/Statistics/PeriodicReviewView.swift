import SwiftUI
import SwiftData

enum ReviewPeriod: String, CaseIterable, Identifiable {
    case week = "最近一周"
    case twoWeeks = "最近两周"
    case month = "最近一月"
    case all = "全部"

    var id: String { rawValue }

    var dateThreshold: Date? {
        let cal = Calendar.current
        switch self {
        case .week: return cal.date(byAdding: .day, value: -7, to: .now)
        case .twoWeeks: return cal.date(byAdding: .day, value: -14, to: .now)
        case .month: return cal.date(byAdding: .month, value: -1, to: .now)
        case .all: return nil
        }
    }
}

@MainActor
final class PeriodicReviewViewModel: ObservableObject {
    @Published var selectedPeriod: ReviewPeriod = .month
    @Published var report: String = ""
    @Published var reportV2: PeriodicReportV2?
    @Published var isLoading = false
    @Published var errorMessage: String?

    func generate(records: [QuestionRecord], settings: AppSettings) async {
        let threshold = selectedPeriod.dateThreshold
        let filtered = threshold == nil ? records : records.filter { $0.createdAt >= threshold! }

        guard !filtered.isEmpty else {
            errorMessage = "该时段没有错题记录"
            return
        }

        let summary = buildSummary(filtered)
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let service = settings.makeDeepSeekService()
            report = try await service.generatePeriodicReport(summary: summary)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 生成结构化 V2 报告（稳定指标 ID + 1-3 条要点）。
    func generateV2(records: [QuestionRecord], settings: AppSettings) async {
        let threshold = selectedPeriod.dateThreshold
        let filtered = threshold == nil ? records : records.filter { $0.createdAt >= threshold! }

        guard !filtered.isEmpty else {
            errorMessage = "该时段没有错题记录"
            return
        }

        let summary = buildSummary(filtered)
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let service = settings.makeDeepSeekService()
            reportV2 = try await service.generatePeriodicReportV2(summary: summary)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func buildSummary(_ records: [QuestionRecord]) -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"

        let earliest = records.map(\.createdAt).min() ?? .now
        let latest = records.map(\.createdAt).max() ?? .now

        var lines: [String] = []
        lines.append("【分析时段】\(dateFormatter.string(from: earliest)) 至 \(dateFormatter.string(from: latest))")
        lines.append("【总错题数】\(records.count)")
        lines.append("")

        // ponytail: frequency helper inline, no separate function needed
        func freq(_ items: [String]) -> [(String, Int)] {
            var d: [String: Int] = [:]
            for i in items where !i.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                d[i.trimmingCharacters(in: .whitespacesAndNewlines), default: 0] += 1
            }
            return d.sorted { $0.value > $1.value }
        }

        let typeCounts = freq(records.map { $0.typeEnum.rawValue })
        lines.append("【各题型错题数】")
        for (type, count) in typeCounts { lines.append("  \(type)：\(count) 题") }
        lines.append("")

        let errorTypes = freq(records.map(\.errorType))
        if !errorTypes.isEmpty {
            lines.append("【高频错误类型】")
            for (name, count) in errorTypes { lines.append("  \(name)：\(count) 次") }
            lines.append("")
        }

        let bugs = freq(records.map(\.thinkingBug))
        if !bugs.isEmpty {
            lines.append("【高频思维漏洞】")
            for (name, count) in bugs { lines.append("  \(name)：\(count) 次") }
            lines.append("")
        }

        let knowledges = freq(records.map(\.knowledgePoint))
        if !knowledges.isEmpty {
            lines.append("【高频知识点】")
            for (name, count) in knowledges.prefix(10) { lines.append("  \(name)：\(count) 次") }
            lines.append("")
        }

        let mastered = records.filter { $0.masteryEnum == .mastered }.count
        let needsWork = records.filter { $0.masteryEnum == .needsWork }.count
        let notReviewed = records.filter { $0.masteryEnum == .notReviewed }.count
        lines.append("【掌握情况】")
        lines.append("  已掌握：\(mastered) 题，待强化：\(needsWork) 题，未复盘：\(notReviewed) 题")
        lines.append("")

        // 按周分组看趋势
        let cal = Calendar.current
        var weekBuckets: [String: Int] = [:]
        for r in records {
            let weekStart = cal.dateInterval(of: .weekOfYear, for: r.createdAt)?.start ?? r.createdAt
            let key = dateFormatter.string(from: weekStart)
            weekBuckets[key, default: 0] += 1
        }
        if weekBuckets.count > 1 {
            lines.append("【每周错题数趋势】")
            for (week, count) in weekBuckets.sorted(by: { $0.key < $1.key }) {
                lines.append("  \(week) 起：\(count) 题")
            }
            lines.append("")
        }

        // 列出具体错题摘要（最多 30 条，避免 token 过多）
        lines.append("【错题明细（摘要）】")
        for (i, r) in records.prefix(30).enumerated() {
            let stem = (r.questionStem.isEmpty ? r.ocrRawText : r.questionStem)
            let short = String(stem.prefix(60)).replacingOccurrences(of: "\n", with: " ")
            lines.append("\(i+1). [\(r.typeEnum.rawValue)] \(short)… | 错因：\(r.errorType) | 漏洞：\(r.thinkingBug)")
        }

        return lines.joined(separator: "\n")
    }
}

struct PeriodicReviewView: View {
    @Environment(\.appTheme) private var theme
    @Query private var records: [QuestionRecord]
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var composition: AppComposition
    @StateObject private var vm = PeriodicReviewViewModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                periodPicker
                generateButton

                if let error = vm.errorMessage {
                    Text(error).foregroundStyle(.red).font(.callout)
                }

                if vm.isLoading {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("AI 正在生成阶段性复盘报告，请稍候…")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                }

                if let report = vm.reportV2 {
                    reportCardV2(report)
                } else if !vm.report.isEmpty {
                    reportCard
                }
            }
        }
        .padding()
        .background(theme.background)
        .navigationTitle("阶段性复盘")
        .inlineNavigationTitle()
    }

    private var periodPicker: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                Label("选择分析时段", systemImage: "calendar")
                    .font(.headline)
                Picker("时段", selection: $vm.selectedPeriod) {
                    ForEach(ReviewPeriod.allCases) { period in
                        Text(period.rawValue).tag(period)
                    }
                }
                .pickerStyle(.segmented)

                let threshold = vm.selectedPeriod.dateThreshold
                let count = threshold == nil ? records.count : records.filter { $0.createdAt >= threshold! }.count
                Text("该时段共 \(count) 道错题")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var generateButton: some View {
        Button {
            Task {
                if composition.analysisMode == .v2 {
                    await vm.generateV2(records: records, settings: settings)
                } else {
                    await vm.generate(records: records, settings: settings)
                }
            }
        } label: {
            Label("生成复盘报告", systemImage: "sparkles")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(vm.isLoading || !settings.hasAPIKey)
    }

    private var reportCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                Label("AI 复盘报告", systemImage: "doc.text")
                    .font(.headline).foregroundStyle(.purple)
                Text(LocalizedStringKey(vm.report))
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
    }

    private func reportCardV2(_ report: PeriodicReportV2) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                Label("AI 复盘报告", systemImage: "doc.text")
                    .font(.headline)
                    .foregroundStyle(.purple)
                Text(report.periodLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(report.sections) { section in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(section.title)
                            .font(.subheadline.weight(.semibold))
                        ForEach(section.bullets, id: \.self) { bullet in
                            Label(bullet, systemImage: "circle.fill")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("report.section.\(section.id)")
                        }
                    }
                }
            }
        }
    }
}

#Preview {
    PeriodicReviewView()
        .environmentObject(AppSettings())
        .modelContainer(for: QuestionRecord.self, inMemory: true)
}
