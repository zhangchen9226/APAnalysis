import SwiftUI

struct MainTabView: View {
    @EnvironmentObject private var navigation: AppNavigationState
    @EnvironmentObject private var composition: AppComposition

    var body: some View {
        TabView(selection: $navigation.selectedSection) {
            NavigationStack { TodayView() }
                .tabItem { Label(AppSection.today.title, systemImage: AppSection.today.systemImage) }
                .tag(AppSection.today)

            NavigationStack { QuestionListView() }
                .tabItem { Label(AppSection.questions.title, systemImage: AppSection.questions.systemImage) }
                .tag(AppSection.questions)

            NavigationStack { TrainingHubView() }
                .tabItem { Label(AppSection.training.title, systemImage: AppSection.training.systemImage) }
                .tag(AppSection.training)

            NavigationStack { MaterialsHubView() }
                .tabItem { Label(AppSection.materials.title, systemImage: AppSection.materials.systemImage) }
                .tag(AppSection.materials)

            NavigationStack { ProfileHubView() }
                .tabItem { Label(AppSection.profile.title, systemImage: AppSection.profile.systemImage) }
                .tag(AppSection.profile)
        }
        .sheet(item: $navigation.presentedSheet) { sheet in
            switch sheet {
            case .addQuestion:
                // 两种模式共用同一保存路径；开关为将来的旧流程恢复预留可逆点
                AddQuestionView()
            }
        }
    }
}

#Preview {
    MainTabView()
        .environmentObject(AppSettings())
        .environmentObject(AppNavigationState())
        .environmentObject(AppComposition(flags: FeatureFlags()))
        .modelContainer(for: QuestionRecord.self, inMemory: true)
}
