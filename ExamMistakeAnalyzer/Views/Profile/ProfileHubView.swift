import SwiftUI

/// 我的：统计与设置始终可用；能力画像 / 职位匹配受学习闭环与外部内容门控。
struct ProfileHubView: View {
    @EnvironmentObject private var composition: AppComposition
    @Environment(\.appTheme) private var theme

    var body: some View {
        List {
            if composition.flags.learningLoopV2 {
                NavigationLink {
                    AbilityProfileView()
                } label: {
                    Label("能力画像", systemImage: "chart.bar.doc.horizontal")
                }
            }

            NavigationLink {
                StatisticsView()
            } label: {
                Label("统计分析", systemImage: "chart.bar.xaxis")
            }

            if composition.flags.positionMatching {
                NavigationLink {
                    PositionEligibilityView(rules: [])
                } label: {
                    Label("职位匹配（免责）", systemImage: "briefcase")
                }
            }

            if composition.flags.examCalendar {
                NavigationLink {
                    ExamCalendarView(snapshot: nil)
                } label: {
                    Label("考试日历", systemImage: "calendar")
                }
            }

            NavigationLink {
                SettingsView()
            } label: {
                Label("设置", systemImage: "gearshape")
            }
        }
        .scrollContentBackground(.hidden)
        .background(theme.background)
        .navigationTitle("我的")
    }
}
