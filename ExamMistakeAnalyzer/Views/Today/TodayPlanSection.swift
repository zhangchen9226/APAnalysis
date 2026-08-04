import SwiftUI

/// 今日计划卡片：最多 3 个主任务，每个任务说明来源与完成规则。
struct TodayPlanSection: View {
    let plan: DailyStudyPlan
    let completedTaskIDs: Set<String>
    let onSelect: (StudyTask) -> Void

    var body: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                Label("今日计划", systemImage: "checklist")
                    .font(.headline)
                if plan.tasks.isEmpty {
                    Text("今天暂无计划任务，先添加错题或设置学习目标吧。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(plan.tasks.prefix(3)), id: \.id) { task in
                        Button { onSelect(task) } label: {
                            taskRow(task, completed: completedTaskIDs.contains(task.id))
                        }
                            .buttonStyle(.plain)
                    }
                    Text("共 \(plan.totalMinutes) 分钟 · 已按时间预算截断")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func taskRow(_ task: StudyTask, completed: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: completed ? "checkmark.circle.fill" : icon(for: task.kind))
                .foregroundStyle(completed ? .green : .blue)
            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.callout.weight(.medium))
                    .strikethrough(completed)
                Text(task.reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("\(task.sourceSection) · 约 \(task.estimatedMinutes) 分钟 · 完成：\(task.completionRule)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Image(systemName: completed ? "checkmark" : "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }

    private func icon(for kind: StudyTaskKind) -> String {
        switch kind {
        case .dueReview: "arrow.triangle.2.circlepath"
        case .weaknessDrill: "target"
        case .politicalTopic: "flag.checkered"
        case .shenlunReading: "newspaper"
        case .shenlunWorkbench: "pencil.and.outline"
        }
    }
}
