import SwiftUI

struct MainTabView: View {
    @EnvironmentObject private var navigation: AppNavigationState

    var body: some View {
        TabView(selection: $navigation.selectedSection) {
            NavigationStack { DashboardView() }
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
                AddQuestionView()
            }
        }
    }
}

#Preview {
    MainTabView()
        .environmentObject(AppSettings())
        .environmentObject(AppNavigationState())
        .modelContainer(for: QuestionRecord.self, inMemory: true)
}
