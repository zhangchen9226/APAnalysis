import SwiftUI

/// 作答编辑器：自己的答案，提交前不可请求反馈。
struct ShenlunAnswerEditorView: View {
    @ObservedObject var vm: ShenlunWorkbenchViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("你的作答")
                .font(.subheadline.weight(.semibold))
            TextEditor(text: $vm.answerDraft)
                .frame(minHeight: 180)
                .padding(8)
                .background(Color.platformTertiaryFill.opacity(0.4))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            if !vm.isSubmitted {
                Button {
                    vm.markSubmitted()
                } label: {
                    Text("提交作答").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(
                    vm.answerDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
            } else {
                Label("已提交，可请求 AI 辅助反馈", systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
            }
        }
    }
}
