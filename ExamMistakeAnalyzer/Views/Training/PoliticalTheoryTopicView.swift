import SwiftUI

/// 单个专题：先学后测，测验通过后记为完成。
struct PoliticalTheoryTopicView: View {
    let item: PoliticalTheoryItem
    @ObservedObject var vm: PoliticalTheoryViewModel
    @State private var selectedAnswer: Int?
    @State private var hasSubmitted = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                CardContainer {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(item.title).font(.headline)
                        Text(item.shortExplanation).font(.callout)
                        ForEach(Array(item.keyPoints.enumerated()), id: \.offset) { _, point in
                            Label(point, systemImage: "checkmark.circle")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        Divider()
                        HStack(spacing: 12) {
                            Text(item.publisher).font(.caption)
                            Text(item.publishedDate).font(.caption)
                            Spacer()
                            Link("来源", destination: item.sourceURL)
                                .font(.caption)
                        }
                        .foregroundStyle(.secondary)
                    }
                }

                ForEach(vm.questions(for: item.id)) { question in
                    quizCard(question)
                }

                if vm.isCompleted(item.id) {
                    Label("已完成", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                }
            }
            .padding()
        }
        .navigationTitle(item.title)
    }

    private func quizCard(_ question: PoliticalTheoryQuestion) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 10) {
                Text(question.stem).font(.callout.weight(.medium))
                ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                    Button {
                        selectedAnswer = index
                        hasSubmitted = false
                    } label: {
                        HStack {
                            Text("\(["A", "B", "C", "D"][safe: index] ?? "?")、\(option)")
                            Spacer()
                            if hasSubmitted, index == question.correctIndex {
                                Image(systemName: "checkmark.circle.fill")
                            } else if hasSubmitted, index == selectedAnswer {
                                Image(systemName: "xmark.circle.fill")
                            }
                        }
                        .padding(10)
                        .background(
                            selectedAnswer == index
                                ? Color.blue.opacity(0.15)
                                : Color.platformTertiaryFill
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }
                if hasSubmitted {
                    Text(question.explanation)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Button {
                        hasSubmitted = true
                        if selectedAnswer == question.correctIndex {
                            vm.markCompleted(itemID: item.id)
                        }
                    } label: {
                        Text("提交答案").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(selectedAnswer == nil)
                }
            }
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
