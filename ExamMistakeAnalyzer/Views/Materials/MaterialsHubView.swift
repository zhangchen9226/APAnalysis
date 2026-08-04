import SwiftUI

/// 素材区入口：申论素材；方法卡、时政等内容在后续任务接入。
struct MaterialsHubView: View {
    var body: some View {
        List {
            NavigationLink {
                StudyCardLibraryView()
            } label: {
                Label("方法卡（离线）", systemImage: "square.stack.3d.up")
            }
            NavigationLink {
                ShenlunMaterialView()
            } label: {
                Label("申论素材", systemImage: "newspaper")
            }
        }
        .navigationTitle("素材")
    }
}
