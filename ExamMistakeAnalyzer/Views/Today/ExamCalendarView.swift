import SwiftUI

/// 考试日历：显示来源与检查时间；过期告警；提醒仅在用户确认后创建。
struct ExamCalendarView: View {
    let snapshot: OfficialContentSnapshot?
    @State private var remindersEnabled = false

    var body: some View {
        Group {
            if let payload = snapshot?.payload, !payload.records.isEmpty {
                List {
                    if let checked = snapshot?.checkedAt {
                        Text("数据检查时间：\(checked.shortDateTime)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(payload.records.filter { $0.kind == .examCalendar }) { record in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(record.normalizedFacts.first ?? record.id)
                                .font(.callout.weight(.medium))
                            HStack(spacing: 10) {
                                Text(record.jurisdiction)
                                Link("官方来源", destination: record.canonicalSourceURL)
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            if OfficialContentService.isStale(record: record, now: .now) {
                                Label("数据可能过期，请以官方公告为准", systemImage: "exclamationmark.triangle")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    Toggle("确认后开启考试提醒", isOn: $remindersEnabled)
                        .font(.callout)
                }
                .platformGroupedListStyle()
            } else {
                ContentUnavailableView(
                    "考试日历尚未上线",
                    systemImage: "calendar",
                    description: Text("内容合同与运营门禁通过后开放。")
                )
            }
        }
        .navigationTitle("考试日历")
    }
}
