import SwiftUI

/// 训练区入口：复盘、专项训练、阶段性报告；后续接入套卷与答题训练。
struct TrainingHubView: View {
    var body: some View {
        List {
            NavigationLink {
                PoliticalTheoryView()
            } label: {
                Label("政治理论", systemImage: "flag.checkered")
            }
            NavigationLink {
                ReviewView()
            } label: {
                Label("复盘训练", systemImage: "arrow.triangle.2.circlepath")
            }
            NavigationLink {
                WeaknessDrillView()
            } label: {
                Label("薄弱专项训练", systemImage: "target")
            }
            NavigationLink {
                PeriodicReviewView()
            } label: {
                Label("阶段性复盘", systemImage: "chart.bar.xaxis")
            }
            NavigationLink {
                ExamPaperReviewListView()
            } label: {
                Label("套卷复盘", systemImage: "doc.text")
            }
        }
        .navigationTitle("训练")
    }
}
