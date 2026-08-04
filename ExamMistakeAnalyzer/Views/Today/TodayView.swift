import SwiftUI
import SwiftData

/// 今日页：到期数、今日计划、快捷录题与入口切换。
struct TodayView: View {
    @EnvironmentObject private var navigation: AppNavigationState
    @EnvironmentObject private var composition: AppComposition
    @Environment(\.modelContext) private var modelContext
    @Query private var records: [QuestionRecord]
    @Query private var shenlunMaterials: [ShenlunMaterialRecord]
    @StateObject private var planVM = TodayPlanViewModel()
    @StateObject private var politicalVM = PoliticalTheoryViewModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                metricsCard
                if composition.flags.learningLoopV2, let plan = planVM.plan {
                    TodayPlanSection(plan: plan)
                }
                quickActions
            }
            .padding()
        }
        .background(Color.platformGroupedBackground)
        .navigationTitle("今日")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    navigation.showAddQuestion()
                } label: {
                    Image(systemName: "plus.circle.fill")
                }
            }
        }
        .onAppear {
            refreshEvidence()
        }
        .onChange(of: records.count) { _, _ in
            refreshEvidence()
        }
    }

    private var metricsCard: some View {
        CardContainer {
            HStack(spacing: 16) {
                VStack(alignment: .leading) {
                    Text("\(dueCount)")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(.orange)
                    Text("今日到期").font(.caption).foregroundStyle(.secondary)
                }
                Divider().frame(height: 44)
                VStack(alignment: .leading) {
                    Text("\(records.count)")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                    Text("错题总数").font(.caption).foregroundStyle(.secondary)
                }
                Divider().frame(height: 44)
                VStack(alignment: .leading) {
                    Text("\(Int(planVM.plan?.totalMinutes ?? 0))")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(.blue)
                    Text("计划分钟").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var quickActions: some View {
        HStack(spacing: 12) {
            ActionButton(title: "添加错题", systemImage: "plus", tint: .blue) {
                navigation.showAddQuestion()
            }
            .accessibilityIdentifier("today.quickCapture")
            ActionButton(title: "开始复盘", systemImage: "play.fill", tint: .orange) {
                navigation.selectedSection = .training
            }
            ActionButton(title: "错题列表", systemImage: "list.bullet", tint: .indigo) {
                navigation.selectedSection = .questions
            }
        }
    }

    private var dueCount: Int {
        ReviewViewModel(now: .now).queue(from: records).count
    }

    private func refreshEvidence() {
        let stats = StatisticsViewModel().compute(from: records)
        let weakness: WeaknessInput
        if let top = stats.typeCounts.max(by: { $0.count < $1.count }), top.count >= 5 {
            weakness = .supported(top.type)
        } else {
            weakness = .insufficientData
        }
        planVM.updateEvidence(
            dueCount: dueCount,
            weakness: weakness,
            politicalAvailable: politicalVM.catalog != nil,
            shenlunAvailable: !shenlunMaterials.isEmpty
        )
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
