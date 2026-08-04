import SwiftUI
import SwiftData

/// 今日页：到期数、今日计划、快捷录题与入口切换。
struct TodayView: View {
    @EnvironmentObject private var navigation: AppNavigationState
    @EnvironmentObject private var composition: AppComposition
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.appTheme) private var theme
    @Query private var records: [QuestionRecord]
    @Query private var shenlunMaterials: [ShenlunMaterialRecord]
    @Query private var studyEvents: [StudyEventRecord]
    @StateObject private var planVM = TodayPlanViewModel()
    @StateObject private var politicalVM = PoliticalTheoryViewModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                metricsCard
                if composition.flags.learningLoopV2, let plan = planVM.plan {
                    TodayPlanSection(
                        plan: plan,
                        completedTaskIDs: completedTaskIDs,
                        onSelect: openTask
                    )
                }
                quickActions
            }
            .padding()
        }
        .background(theme.background)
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
        .onChange(of: evidenceSignature) { _, _ in
            refreshEvidence()
        }
        .onChange(of: shenlunMaterials.count) { _, _ in
            refreshEvidence()
        }
        .onChange(of: settings.dailyStudyMinutes) { _, _ in
            refreshEvidence()
        }
        .onReceive(NotificationCenter.default.publisher(for: .learningDataDidChange)) { _ in
            politicalVM.reloadProgress()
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

    private var evidenceSignature: String {
        records.map {
            "\($0.id.uuidString)|\($0.masteryStatus)|\($0.nextReviewAt?.timeIntervalSince1970 ?? 0)"
        }.sorted().joined(separator: ";")
    }

    private var completedTaskIDs: Set<String> {
        guard let plan = planVM.plan else { return [] }
        return Set(plan.tasks.compactMap { task in
            let count = studyEvents
                .filter { $0.planTaskKey == task.id }
                .map(\.attemptedCount)
                .reduce(0, +)
            return count >= task.requiredEventCount ? task.id : nil
        })
    }

    private func refreshEvidence() {
        planVM.availableMinutes = settings.dailyStudyMinutes
        let weakness: WeaknessInput
        let grouped = Dictionary(grouping: records, by: \.typeEnum)
        let supported = grouped.compactMap { type, values -> (QuestionType, Double)? in
            guard values.count >= 5 else { return nil }
            let weak = values.filter { $0.masteryEnum != .mastered }.count
            return (type, Double(weak) / Double(values.count))
        }
        if let top = supported.max(by: { $0.1 < $1.1 }) {
            weakness = .supported(top.0)
        } else {
            weakness = .insufficientData
        }
        planVM.updateEvidence(
            dueCount: dueCount,
            weakness: weakness,
            politicalAvailable: composition.flags.politicalTheory
                && politicalVM.hasIncompleteItems,
            shenlunAvailable: !shenlunMaterials.isEmpty
        )
    }

    private func openTask(_ task: StudyTask) {
        switch task.kind {
        case .dueReview, .weaknessDrill, .politicalTopic:
            navigation.selectedSection = .training
        case .shenlunReading, .shenlunWorkbench:
            navigation.selectedSection = .materials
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
