import SwiftUI

struct QuestionRowView: View {
    let record: QuestionRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(record.stemSummary.isEmpty ? "（无题干）" : record.stemSummary)
                .font(.subheadline)
                .lineLimit(2)
                .foregroundStyle(.primary)

            HStack(spacing: 8) {
                TypeBadge(type: record.typeEnum)
                StatusBadge(status: record.masteryEnum)
                Spacer()
                if record.hasAIAnalysis {
                    Image(systemName: "sparkles")
                        .font(.caption2)
                        .foregroundStyle(.purple)
                }
            }

            HStack(spacing: 16) {
                AnswerBadge(label: "正确", value: record.correctAnswer, isCorrect: true)
                AnswerBadge(label: "我的", value: record.userAnswer, isCorrect: false)
                Spacer()
                Text(record.createdAt.shortDateTime)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
