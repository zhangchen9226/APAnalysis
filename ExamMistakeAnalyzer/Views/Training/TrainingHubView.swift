import SwiftUI

/// 训练区入口：基础复盘始终可用；学习闭环扩展（套卷、政治理论等）受 `learningLoopV2` 门控。
struct TrainingHubView: View {
    @EnvironmentObject private var composition: AppComposition
    @Environment(\.appTheme) private var theme

    var body: some View {
        List {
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

            if composition.flags.learningLoopV2 {
                Section("学习闭环") {
                    if composition.flags.politicalTheory {
                        NavigationLink {
                            PoliticalTheoryView()
                        } label: {
                            Label("政治理论", systemImage: "flag.checkered")
                        }
                    }
                    NavigationLink {
                        ExamPaperReviewListView()
                    } label: {
                        Label("套卷复盘", systemImage: "doc.text")
                    }
                    if composition.flags.interviewPractice {
                        NavigationLink {
                            InterviewPracticeView()
                        } label: {
                            Label("面试练习", systemImage: "mic")
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(theme.background)
        .navigationTitle("训练")
    }
}
