import SwiftUI

struct MainTabView: View {
    var body: some View {
        TabView {
            DashboardView()
                .tabItem { Label("首页", systemImage: "house") }

            QuestionListView()
                .tabItem { Label("错题", systemImage: "list.bullet.rectangle") }

            ReviewView()
                .tabItem { Label("复盘", systemImage: "arrow.triangle.2.circlepath") }

            StatisticsView()
                .tabItem { Label("统计", systemImage: "chart.bar.xaxis") }

            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape") }
        }
    }
}

#Preview {
    MainTabView()
        .environmentObject(AppSettings())
        .modelContainer(for: QuestionRecord.self, inMemory: true)
}
