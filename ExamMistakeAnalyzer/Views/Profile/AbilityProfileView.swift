import SwiftUI
import SwiftData

/// 能力画像：先弱项与趋势，再模块卡、错因复发、速度/准确率与历史计数。
struct AbilityProfileView: View {
    @Environment(\.appTheme) private var theme
    @Query private var questions: [QuestionRecord]
    @Query private var events: [StudyEventRecord]
    @Query private var papers: [ExamPaperReview]
    @StateObject private var vm = AbilityProfileViewModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let profile = vm.profile {
                    if profile.supportedWeaknesses.isEmpty {
                        CardContainer {
                            Label("暂无明显弱项（样本不足）", systemImage: "checkmark.shield")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        weaknessesCard(profile.supportedWeaknesses)
                    }
                    metricsCard(profile)
                    if !profile.moduleCounts.isEmpty {
                        moduleCard(profile)
                    }
                    if !profile.errorRecurrence.isEmpty {
                        recurrenceCard(profile)
                    }
                    historyCard(profile)
                } else {
                    ProgressView()
                }
            }
            .padding()
        }
        .background(theme.background)
        .navigationTitle("能力画像")
        .onAppear {
            vm.refresh(questions: questions, events: events, papers: papers)
        }
    }

    private func weaknessesCard(_ weaknesses: [WeaknessRank]) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 10) {
                Label("需要重点关注的弱项", systemImage: "target")
                    .font(.headline)
                ForEach(weaknesses.prefix(3), id: \.errorCode) { weakness in
                    HStack {
                        Text(weakness.errorCode.rawValue)
                            .font(.callout.weight(.medium))
                        Spacer()
                        Text("\(weakness.sampleCount) 次样本")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                NavigationLink {
                    TrainingHubView()
                } label: {
                    Label("去训练", systemImage: "arrow.right.circle")
                        .font(.callout)
                }
            }
        }
    }

    private func metricsCard(_ profile: AbilityProfile) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 10) {
                Label("指标（证据分离）", systemImage: "chart.bar")
                    .font(.headline)
                ForEach(profile.metrics) { metric in
                    HStack {
                        Text(metric.title)
                            .font(.callout)
                        Spacer()
                        if let value = metric.value {
                            Text(format(value))
                                .font(.callout.weight(.semibold))
                        } else {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("数据不足")
                                    .font(.callout)
                                    .foregroundStyle(.orange)
                                if let reason = metric.insufficientDataReason {
                                    Text(reason)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .multilineTextAlignment(.trailing)
                                }
                            }
                        }
                    }
                    Text("来源：\(metric.sourceDescription) · 样本 \(metric.sampleSize)\(rangeText(metric.dateRange))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func moduleCard(_ profile: AbilityProfile) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 8) {
                Text("模块错题分布").font(.headline)
                ForEach(profile.moduleCounts, id: \.type) { item in
                    HStack {
                        Text(item.type.rawValue).font(.callout)
                        Spacer()
                        Text("\(item.count)").font(.callout.weight(.medium))
                    }
                }
            }
        }
    }

    private func recurrenceCard(_ profile: AbilityProfile) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 8) {
                Text("错因复发").font(.headline)
                ForEach(profile.errorRecurrence, id: \.code) { item in
                    HStack {
                        Text(item.code.rawValue).font(.callout)
                        Spacer()
                        Text("\(item.count) 次").font(.callout)
                    }
                }
            }
        }
    }

    private func historyCard(_ profile: AbilityProfile) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 8) {
                Text("历史计数").font(.headline)
                Text("总错题 \(profile.historicalCounts.total) · 已掌握 \(profile.historicalCounts.mastered) · 待强化 \(profile.historicalCounts.needsWork)")
                    .font(.callout)
            }
        }
    }

    private func format(_ value: Double) -> String {
        if value <= 1.5, value >= 0 {
            return "\(Int((value * 100).rounded()))%"
        }
        return String(format: "%.1f", value)
    }

    private func rangeText(_ range: ClosedRange<Date>?) -> String {
        guard let range else { return "" }
        return " · \(range.lowerBound.shortDate)~\(range.upperBound.shortDate)"
    }
}
