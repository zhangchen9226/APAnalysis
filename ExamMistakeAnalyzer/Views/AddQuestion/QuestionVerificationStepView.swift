import SwiftUI

/// 可选的题目校对页，只处理 OCR、题干、选项与标签。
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
            }
        }
        #endif
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("校对题目")
                .font(.headline)
                .accessibilityIdentifier("capture.title")
            Spacer()
            Text("第 \(index + 1)/\(vm.drafts.count) 题")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button {
                vm.returnToAnswer(at: index)
            } label: {
                Text("返回作答")
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("capture.saveStep")
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
    }

    private var bottomBar: some View {
        Button {
            vm.returnToAnswer(at: index)
        } label: {
            Label("完成校对，返回作答", systemImage: "checkmark")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .accessibilityIdentifier("capture.verificationDone")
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
