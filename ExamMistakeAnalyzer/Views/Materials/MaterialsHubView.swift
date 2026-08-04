import SwiftUI

/// 素材区：方法卡始终可用；申论 V2 素材库/工作台受 `shenlunV2` 门控。
struct MaterialsHubView: View {
    @EnvironmentObject private var composition: AppComposition
    @Environment(\.appTheme) private var theme

    var body: some View {
        List {
            NavigationLink {
                StudyCardLibraryView()
            } label: {
                Label("方法卡（离线）", systemImage: "square.stack.3d.up")
            }

            // 素材库入口始终保留（兼容既有申论能力）；工作台与 V2 分析管线受开关控制。
            NavigationLink {
                ShenlunMaterialView()
            } label: {
                Label("申论素材", systemImage: "newspaper")
            }

            if composition.flags.shenlunV2 {
                NavigationLink {
                    ShenlunWorkbenchView()
                } label: {
                    Label("申论答题工作台", systemImage: "pencil.and.outline")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(theme.background)
        .navigationTitle("素材")
    }
}
