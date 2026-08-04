import SwiftUI
import SwiftData

/// 第二步：校对。导入内容折叠成 44–56pt 摘要，编辑器占满剩余高度。
struct QuestionVerificationStepView: View {
    @ObservedObject var vm: AddQuestionViewModel
    @EnvironmentObject private var settings: AppSettings
    let index: Int

    private var draft: QuestionDraft? {
        vm.drafts.indices.contains(index) ? vm.drafts[index] : nil
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if let draft {
                QuestionDraftEditor(
                    draft: draft,
                    retryDisabled: vm.isRecognizingBatch || vm.isSaving
                ) {
                    Task { await vm.recognize(draft: draft, settings: settings) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView("没有可校对的草稿", systemImage: "doc.text")
            }
        }
        .safeAreaInset(edge: .bottom) {
            bottomBar
        }
        #if os(iOS)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Button("完成") { dismissKeyboard() }
                Spacer()
                Button("上一题") { vm.goToPreviousDraft() }
                Button("下一题") { vm.goToNextDraft() }
            }
        }
        #endif
    }

    /// 44–56pt 的折叠摘要 + 进度 + 直达保存。
    private var header: some View {
        HStack(spacing: 12) {
            Text("添加错题")
                .font(.headline)
                .accessibilityIdentifier("capture.title")
            Spacer()
            Text("第 \(index + 1)/\(vm.drafts.count) 题")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button {
                vm.goToSaveStep()
            } label: {
                Text("保存")
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("capture.saveStep")
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
    }

    private var bottomBar: some View {
        HStack {
            Button {
                vm.goToPreviousDraft()
            } label: {
                Label("上一题", systemImage: "chevron.left")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("capture.previous")

            Button {
                vm.goToNextDraft()
            } label: {
                Label(
                    vm.drafts.indices.last == index ? "保存" : "下一题",
                    systemImage: "chevron.right"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("capture.next")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func dismissKeyboard() {
        #if canImport(UIKit)
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
        #endif
    }
}
