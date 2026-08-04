import SwiftUI
import SwiftData

/// 申论答题工作台：任务要求、素材批注、要点、作答与两版对比。
struct ShenlunWorkbenchView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var vm = ShenlunWorkbenchViewModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                CardContainer {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("题目要求")
                            .font(.subheadline.weight(.semibold))
                        TextEditor(text: $vm.taskRequirement)
                            .frame(minHeight: 80)
                            .padding(6)
                            .background(Color.platformTertiaryFill.opacity(0.4))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }

                CardContainer {
                    ShenlunAnnotationView(vm: vm)
                }

                CardContainer {
                    candidatePointsCard
                }

                CardContainer {
                    ShenlunAnswerEditorView(vm: vm)
                }

                if !vm.draftVersions.isEmpty {
                    CardContainer {
                        draftVersionsCard
                    }
                }

                if let feedback = vm.feedback {
                    ShenlunFeedbackView(feedback: feedback)
                }

                if let error = vm.errorMessage {
                    Text(error).font(.callout).foregroundStyle(.red)
                }

                Button {
                    Task {
                        await vm.requestFeedback { answer, points in
                            try await settings.makeDeepSeekService()
                                .generateShenlunFeedback(
                                    answer: answer,
                                    candidatePoints: points
                                )
                        }
                    }
                } label: {
                    if vm.isGeneratingFeedback {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("生成反馈中…")
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        Text("请求 AI 辅助反馈")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!vm.canRequestFeedback || vm.isGeneratingFeedback)
            }
            .padding()
        }
        .navigationTitle("申论答题工作台")
    }

    private var candidatePointsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("候选要点")
                .font(.subheadline.weight(.semibold))
            if vm.candidatePoints.isEmpty {
                Text("从素材库中选择要点后自动加入")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(vm.candidatePoints, id: \.text) { point in
                Label(point.text, systemImage: "checkmark.circle")
                    .font(.callout)
            }
        }
    }

    private var draftVersionsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("作答版本（\(vm.draftVersions.count)）")
                .font(.subheadline.weight(.semibold))
            ForEach(vm.draftVersions) { version in
                VStack(alignment: .leading, spacing: 4) {
                    Text(version.createdAt.shortDateTime)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(version.content)
                        .font(.callout)
                }
            }
            Button("保存当前版本") {
                vm.saveDraftVersion()
            }
            .buttonStyle(.bordered)
        }
    }
}
