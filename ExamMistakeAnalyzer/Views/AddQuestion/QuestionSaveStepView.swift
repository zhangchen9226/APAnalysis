import SwiftUI
import SwiftData

/// 第三步：保存。有效题独立保存，无效题保留可编辑入口。
struct QuestionSaveStepView: View {
    @ObservedObject var vm: AddQuestionViewModel
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettings
    @State private var analyzeAfterSave = false
    @State private var isSaving = false

    /// 宽屏右侧栏中的紧凑模式。
    var compact = false

    private var storage: StorageService { StorageService(context: modelContext) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !compact {
                    Text("添加错题")
                        .font(.headline)
                        .accessibilityIdentifier("capture.title")
                }

                summaryCard
                statusList

                Toggle("保存后后台分析", isOn: $analyzeAfterSave)
                    .accessibilityIdentifier("capture.analyzeAfterSave")

                Button {
                    save()
                } label: {
                    if isSaving {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("保存中…")
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        Text("保存有效题目")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .controlSize(.large)
                .disabled(isSaving || vm.savedResult != nil || vm.prepareSave().validRecords.isEmpty)
                .accessibilityIdentifier("capture.saveValid")

                if let result = vm.savedResult {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("已保存 \(result.savedCount) 题")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.green)
                            .accessibilityIdentifier("capture.savedConfirmation")
                        Button("完成") { dismiss() }
                            .buttonStyle(.bordered)
                    }
                }

                if let error = vm.errorMessage {
                    Text(error)
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            }
            .padding()
        }
    }

    private var summaryCard: some View {
        let preparation = vm.prepareSave()
        return CardContainer {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 16) {
                    VStack(alignment: .leading) {
                        Text("\(preparation.validRecords.count)")
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .accessibilityIdentifier("capture.validCount")
                        Text("可保存").font(.caption).foregroundStyle(.secondary)
                    }
                    Divider().frame(height: 40)
                    VStack(alignment: .leading) {
                        Text("\(preparation.invalidDraftIndexes.count)")
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .foregroundStyle(.red)
                        Text("需处理").font(.caption).foregroundStyle(.secondary)
                    }
                    Divider().frame(height: 40)
                    VStack(alignment: .leading) {
                        Text("\(preparation.needsReviewIndexes.count)")
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .foregroundStyle(.orange)
                        Text("待补录").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var statusList: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(vm.drafts.enumerated()), id: \.element.id) { index, draft in
                HStack {
                    Text("第 \(index + 1) 题")
                        .font(.callout.weight(.medium))
                    Spacer()
                    switch draft.validity {
                    case .valid:
                        Label("有效", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    case .invalid(let reason):
                        Label(reason, systemImage: "xmark.circle.fill")
                            .foregroundStyle(.red)
                    case .needsReview(let reason):
                        Label(reason, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                    Button("修改") {
                        vm.goToVerify(at: index)
                    }
                    .buttonStyle(.bordered)
                    .disabled(draft.validity == .valid)
                }
                .font(.caption)
            }
        }
    }

    private func save() {
        isSaving = true
        vm.errorMessage = nil
        Task {
            do {
                _ = try await vm.saveValidDrafts(
                    analyzeAfterSave: analyzeAfterSave,
                    storage: storage,
                    settings: settings
                )
            } catch {
                vm.errorMessage = error.localizedDescription
            }
            isSaving = false
        }
    }
}
