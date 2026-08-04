import SwiftUI
import SwiftData

/// 卡片复习：答案隐藏直到翻面；翻面后自评产生学习事件。
struct StudyCardReviewView: View {
    let cards: [StudyCard]
    @Environment(\.modelContext) private var modelContext
    @StateObject private var vm = StudyCardReviewViewModel()
    @State private var saveError: String?

    private var eventStore: StudyEventStore { StudyEventStore(context: modelContext) }

    var body: some View {
        Group {
            if let card = vm.currentCard {
                cardView(card)
            } else {
                ContentUnavailableView(
                    "本轮卡片已完成",
                    systemImage: "checkmark.seal",
                    description: Text("已按你的自评安排下次复习时间。")
                )
            }
        }
        .navigationTitle("卡片复习")
        .onAppear {
            vm.start(cards: cards)
        }
    }

    private func cardView(_ card: StudyCard) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                CardContainer {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(card.front)
                            .font(.headline)
                            .accessibilityIdentifier("card.front")
                        if vm.isFlipped {
                            Divider()
                            Text(card.back)
                                .font(.callout)
                                .accessibilityIdentifier("card.back")
                            if !card.workedExample.isEmpty {
                                Label(card.workedExample, systemImage: "function")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            if !card.trap.isEmpty {
                                Label(card.trap, systemImage: "exclamationmark.triangle")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }
                            Text("来源：\(card.source) · 审核：\(card.reviewer) · v\(card.version)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                if !vm.isFlipped {
                    Button {
                        vm.flip()
                    } label: {
                        Text("翻面看答案")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("card.flip")
                } else {
                    VStack(spacing: 10) {
                        Text("自评记忆程度").font(.subheadline.weight(.semibold))
                        HStack(spacing: 8) {
                            ForEach(StudyCardReviewConfidence.allCases, id: \.rawValue) { confidence in
                                Button {
                                    do {
                                        try vm.respond(confidence: confidence, eventStore: eventStore)
                                        saveError = nil
                                    } catch {
                                        saveError = "复习进度保存失败：\(error.localizedDescription)"
                                    }
                                } label: {
                                    Text("\(confidence.rawValue)")
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        Text("1=忘记 2=模糊 3=想起 4=牢固 5=掌握")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        if let saveError {
                            Text(saveError).font(.caption).foregroundStyle(.red)
                        }
                    }
                }
            }
            .padding()
        }
    }
}
