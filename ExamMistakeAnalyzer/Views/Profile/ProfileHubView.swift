import SwiftUI

/// 我的：统计、目标/同步状态、设置。
struct ProfileHubView: View {
    var body: some View {
        List {
            NavigationLink {
                AbilityProfileView()
            } label: {
                Label("能力画像", systemImage: "chart.bar.doc.horizontal")
            }
            NavigationLink {
                StatisticsView()
            } label: {
                Label("统计分析", systemImage: "chart.bar.xaxis")
            }
            NavigationLink {
                SettingsView()
            } label: {
                Label("设置", systemImage: "gearshape")
            }
        }
        .navigationTitle("我的")
    }
}
