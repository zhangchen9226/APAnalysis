import SwiftUI
import SwiftData
import Charts

struct StatisticsView: View {
    @Query private var records: [QuestionRecord]
    @Environment(\.appTheme) private var theme
    private let vm = StatisticsViewModel()
    private var data: StatisticsData { vm.compute(from: records) }

    var body: some View {
        Group {
            if records.isEmpty {
                EmptyStateView(systemImage: "chart.bar", title: "暂无统计数据",
                               subtitle: "添加错题后这里会展示你的学习分析")
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        masteryCard
                        abilityProfileEntry
                        periodicReviewEntry
                        weaknessDrillEntry
                        typeCard
                        if !data.topErrorTypes.isEmpty { rankCard("高频错误类型", "exclamationmark.triangle", data.topErrorTypes, .red) }
                        if !data.topThinkingBugs.isEmpty { rankCard("高频思维漏洞", "brain.head.profile", data.topThinkingBugs, .orange) }
                        if !data.topTags.isEmpty { rankCard("高频标签", "tag", data.topTags, .accentColor) }
                        trendCard
                    }
                    .padding()
                }
                .background(theme.background)
            }
        }
        .navigationTitle("统计分析")
    }

    private var periodicReviewEntry: some View {
        NavigationLink {
            PeriodicReviewView()
        } label: {
            CardContainer {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("阶段性复盘报告", systemImage: "sparkles")
                            .font(.headline).foregroundStyle(.purple)
                        Text("AI 综合分析你的错题趋势、薄弱环节和进步情况")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var abilityProfileEntry: some View {
        NavigationLink {
            AbilityProfileView()
        } label: {
            CardContainer {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("能力画像", systemImage: "chart.bar.doc.horizontal")
                            .font(.headline).foregroundStyle(.indigo)
                        Text("证据分离的指标：只显示有样本支撑的能力数据")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var weaknessDrillEntry: some View {
        NavigationLink {
            WeaknessDrillView()
        } label: {
            CardContainer {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("薄弱专项训练", systemImage: "brain.head.profile")
                            .font(.headline).foregroundStyle(.teal)
                        Text("AI 根据你的薄弱知识点，针对性出模拟练习题")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - 掌握率
    private var masteryCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                Text("掌握情况").font(.headline)
                HStack(spacing: 20) {
                    VStack(alignment: .leading) {
                        Text("\(Int(data.masteryRate * 100))%")
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .foregroundStyle(.green)
                        Text("掌握率").font(.caption).foregroundStyle(.secondary)
                    }
                    Divider().frame(height: 50)
                    VStack(alignment: .leading) {
                        Text("\(data.needsWorkCount)")
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .foregroundStyle(.orange)
                        Text("待强化").font(.caption).foregroundStyle(.secondary)
                    }
                    Divider().frame(height: 50)
                    VStack(alignment: .leading) {
                        Text("\(data.total)")
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                        Text("总错题").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - 题型分布
    private var typeCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                Text("各题型错题数量").font(.headline)
                Chart(data.typeCounts, id: \.type) { item in
                    BarMark(
                        x: .value("数量", item.count),
                        y: .value("题型", item.type.rawValue)
                    )
                    .foregroundStyle(item.type.color)
                    .annotation(position: .trailing) {
                        Text("\(item.count)").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(height: CGFloat(data.typeCounts.count * 40 + 20))
            }
        }
    }

    // MARK: - 排行卡片（错误类型/思维漏洞/标签）
    private func rankCard(_ title: String, _ icon: String,
                          _ items: [(name: String, count: Int)], _ tint: Color) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 10) {
                Label(title, systemImage: icon).font(.headline).foregroundStyle(tint)
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack {
                        Text("\(index + 1)").font(.caption.weight(.bold))
                            .frame(width: 20)
                            .foregroundStyle(.secondary)
                        Text(item.name).font(.callout).lineLimit(1)
                        Spacer()
                        Text("\(item.count)")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(tint.opacity(0.15)).foregroundStyle(tint)
                            .clipShape(Capsule())
                    }
                }
            }
        }
    }

    // MARK: - 30 天趋势
    private var trendCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                Text("最近 30 天错题趋势").font(.headline)
                Chart(data.trend30Days, id: \.date) { item in
                    LineMark(
                        x: .value("日期", item.date, unit: .day),
                        y: .value("数量", item.count)
                    )
                    .foregroundStyle(Color.accentColor)
                    .interpolationMethod(.catmullRom)
                    AreaMark(
                        x: .value("日期", item.date, unit: .day),
                        y: .value("数量", item.count)
                    )
                    .foregroundStyle(Color.accentColor.opacity(0.15))
                    .interpolationMethod(.catmullRom)
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.month(.defaultDigits).day())
                    }
                }
                .frame(height: 180)
            }
        }
    }
}

#Preview {
    StatisticsView()
        .modelContainer(for: QuestionRecord.self, inMemory: true)
}
