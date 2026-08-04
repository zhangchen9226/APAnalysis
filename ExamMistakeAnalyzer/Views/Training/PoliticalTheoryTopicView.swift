import SwiftUI

/// 单个专题：先学后测，测验通过后记为完成。
struct PoliticalTheoryTopicView: View {
    let item: PoliticalTheoryItem
    @ObservedObject var vm: PoliticalTheoryViewModel
    @Environment(\.modelContext) private var modelContext
    @State private var selectedAnswers: [String: Int] = [:]
    @State private var submittedIDs: Set<String> = []
    @State private var correctIDs: Set<String> = []
    @State private var saveError: String?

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
                if let saveError {
                    Text(saveError)
                        .font(.callout)
                        .foregroundStyle(.red)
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
                        selectedAnswers[question.id] = index
                        submittedIDs.remove(question.id)
                        correctIDs.remove(question.id)
                    } label: {
                        HStack {
                            Text("\(["A", "B", "C", "D"][safe: index] ?? "?")、\(option)")
                            Spacer()
                            if submittedIDs.contains(question.id), index == question.correctIndex {
                                Image(systemName: "checkmark.circle.fill")
                            } else if submittedIDs.contains(question.id), index == selectedAnswers[question.id] {
                                Image(systemName: "xmark.circle.fill")
                            }
                        }
                        .padding(10)
                        .background(
                            selectedAnswers[question.id] == index
                                ? Color.blue.opacity(0.15)
                                : Color.platformTertiaryFill
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }
                if submittedIDs.contains(question.id) {
                    Text(question.explanation)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Button {
                        submittedIDs.insert(question.id)
                        if selectedAnswers[question.id] == question.correctIndex {
                            correctIDs.insert(question.id)
                        }
                        let questionIDs = Set(vm.questions(for: item.id).map(\.id))
                        if !questionIDs.isEmpty, correctIDs.isSuperset(of: questionIDs) {
                            do {
                                try vm.markCompleted(
                                    itemID: item.id,
                                    eventStore: StudyEventStore(context: modelContext)
                                )
                                saveError = nil
                            } catch {
                                saveError = "完成进度保存失败：\(error.localizedDescription)"
                            }
                        }
                    } label: {
                        Text("提交答案").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(selectedAnswers[question.id] == nil)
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
