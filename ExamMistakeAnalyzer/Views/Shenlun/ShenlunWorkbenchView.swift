import SwiftUI
import SwiftData

/// 申论答题工作台：任务要求、素材批注、要点、作答与两版对比。
struct ShenlunWorkbenchView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var vm = ShenlunWorkbenchViewModel()
    @Query(sort: \ShenlunPracticeRecord.updatedAt, order: .reverse)
    private var savedPractices: [ShenlunPracticeRecord]
    @Query(sort: \ShenlunMaterialRecord.priority)
    private var availableMaterials: [ShenlunMaterialRecord]
    @State private var currentRecord: ShenlunPracticeRecord?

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
                                    taskRequirement: vm.taskRequirement,
                                    answer: answer,
                                    candidatePoints: points
                                )
                        }
                        persist()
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
        .onAppear(perform: restoreOrCreate)
        .onDisappear(perform: persist)
        .onChange(of: vm.taskRequirement) { _, _ in persist() }
        .onChange(of: vm.answerDraft) { _, _ in persist() }
        .onChange(of: vm.isSubmitted) { _, _ in persist() }
        .onChange(of: vm.annotations) { _, _ in persist() }
        .onChange(of: vm.candidatePoints) { _, _ in persist() }
        .onChange(of: vm.draftVersions) { _, _ in persist() }
    }

    private func restoreOrCreate() {
        if let existing = savedPractices.first {
            currentRecord = existing
            vm.restore(from: existing)
        } else {
            let record = ShenlunPracticeRecord()
            modelContext.insert(record)
            currentRecord = record
            do {
                try modelContext.save()
            } catch {
                modelContext.rollback()
                currentRecord = nil
                vm.errorMessage = "工作台创建失败：\(error.localizedDescription)"
            }
        }
    }

    private func persist() {
        guard let currentRecord else { return }
        vm.persist(to: currentRecord)
        do {
            try modelContext.save()
        } catch {
            vm.errorMessage = "工作台保存失败：\(error.localizedDescription)"
        }
    }

    private var candidatePointsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("候选要点")
                .font(.subheadline.weight(.semibold))
            if vm.candidatePoints.isEmpty {
                Text("从下方已审核素材中选择要点")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(vm.candidatePoints, id: \.text) { point in
                HStack {
                    Label(point.text, systemImage: "checkmark.circle")
                        .font(.callout)
                    Spacer()
                    Button("移除") { vm.toggleCandidatePoint(point) }
                        .font(.caption)
                }
            }
            if availableMaterials.isEmpty {
                Text("素材库暂无可选内容，请先分析文章。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Divider()
                Text("选择素材").font(.caption.weight(.semibold))
                ForEach(selectableMaterials, id: \.id) { material in
                    let point = candidatePoint(from: material)
                    Button {
                        vm.toggleCandidatePoint(point)
                    } label: {
                        HStack(alignment: .top) {
                            Image(systemName: vm.candidatePoints.contains(where: { $0.text == point.text })
                                  ? "checkmark.circle.fill" : "circle")
                            VStack(alignment: .leading, spacing: 2) {
                                Text(material.itemText)
                                    .font(.callout)
                                    .multilineTextAlignment(.leading)
                                Text(material.sourceTitle)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var selectableMaterials: [ShenlunMaterialRecord] {
        var seen = Set<String>()
        return availableMaterials.filter { seen.insert($0.groupKey).inserted }.prefix(12).map { $0 }
    }

    private func candidatePoint(from material: ShenlunMaterialRecord) -> ShenlunCandidatePoint {
        ShenlunCandidatePoint(
            text: material.itemText,
            evidenceExcerpt: material.sourceExcerpt
        )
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
