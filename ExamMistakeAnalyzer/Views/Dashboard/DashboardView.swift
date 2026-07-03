import SwiftUI
import SwiftData
import Charts

struct DashboardView: View {
    @Query(sort: \QuestionRecord.createdAt, order: .reverse) private var records: [QuestionRecord]

    @State private var showAddSheet = false
    @State private var goToList = false
    @State private var goToReview = false

    private let vm = DashboardViewModel()

    private var metrics: DashboardMetrics { vm.metrics(from: records) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    metricsGrid
                    quickActions
                    if !metrics.typeDistribution.isEmpty {
                        typeDistributionCard
                    }
                    trendCard
                }
                .padding()
            }
            .background(Color.platformGroupedBackground)
            .navigationTitle("行测错题分析")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showAddSheet = true } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                }
            }
            .sheet(isPresented: $showAddSheet) {
                AddQuestionView()
            }
            .navigationDestination(isPresented: $goToList) { QuestionListView() }
            .navigationDestination(isPresented: $goToReview) { ReviewView() }
        }
    }

    // MARK: - 指标卡片
    private var metricsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            MetricCard(title: "今日新增", value: "\(metrics.todayNew)", systemImage: "calendar.badge.plus", tint: .blue)
            MetricCard(title: "错题总数", value: "\(metrics.total)", systemImage: "tray.full", tint: .indigo)
            MetricCard(title: "待复盘", value: "\(metrics.dueForReview)", systemImage: "exclamationmark.bubble", tint: .orange)
            MetricCard(title: "已掌握", value: "\(metrics.mastered)", systemImage: "checkmark.seal", tint: .green)
        }
    }

    // MARK: - 快捷按钮
    private var quickActions: some View {
        HStack(spacing: 12) {
            ActionButton(title: "添加错题", systemImage: "plus", tint: .blue) { showAddSheet = true }
            ActionButton(title: "开始复盘", systemImage: "play.fill", tint: .orange) { goToReview = true }
            ActionButton(title: "查看列表", systemImage: "list.bullet", tint: .indigo) { goToList = true }
        }
    }

    // MARK: - 题型占比
    private var typeDistributionCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                Text("各题型错题占比").font(.headline)
                Chart(metrics.typeDistribution, id: \.type) { item in
                    SectorMark(
                        angle: .value("数量", item.count),
                        innerRadius: .ratio(0.55),
                        angularInset: 1.5
                    )
                    .foregroundStyle(item.type.color)
                    .annotation(position: .overlay) {
                        if item.count > 0 {
                            Text("\(item.count)").font(.caption2).foregroundStyle(.white)
                        }
                    }
                }
                .frame(height: 180)

                // 图例
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                    ForEach(metrics.typeDistribution, id: \.type) { item in
                        HStack(spacing: 6) {
                            Circle().fill(item.type.color).frame(width: 8, height: 8)
                            Text("\(item.type.rawValue) \(item.count)").font(.caption)
                        }
                    }
                }
            }
        }
    }

    // MARK: - 7 天趋势
    private var trendCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                Text("最近 7 天新增趋势").font(.headline)
                Chart(metrics.last7DaysTrend, id: \.date) { item in
                    BarMark(
                        x: .value("日期", item.date, unit: .day),
                        y: .value("数量", item.count)
                    )
                    .foregroundStyle(Color.accentColor.gradient)
                    .cornerRadius(4)
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { value in
                        AxisValueLabel(format: .dateTime.month(.defaultDigits).day())
                    }
                }
                .frame(height: 160)
            }
        }
    }
}

// MARK: - 子组件
private struct MetricCard: View {
    let title: String
    let value: String
    let systemImage: String
    let tint: Color
    var body: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(tint)
                Text(value)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct ActionButton: View {
    let title: String
    let systemImage: String
    let tint: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: systemImage).font(.headline)
                Text(title).font(.caption.weight(.medium))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(tint.opacity(0.15))
            .foregroundStyle(tint)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    DashboardView()
        .environmentObject(AppSettings())
        .modelContainer(for: QuestionRecord.self, inMemory: true)
}
