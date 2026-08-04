import SwiftUI
import SwiftData

/// 套卷复盘列表。
struct ExamPaperReviewListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ExamPaperReview.dateTaken, order: .reverse)
    private var reviews: [ExamPaperReview]

    var body: some View {
        List {
            if reviews.isEmpty {
                ContentUnavailableView(
                    "还没有套卷复盘",
                    systemImage: "doc.text",
                    description: Text("记录一次限时套卷，追踪准确率与速度。")
                )
            } else {
                ForEach(reviews) { review in
                    NavigationLink {
                        ExamPaperReviewDetailView(review: review)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(review.paperName.isEmpty ? "未命名套卷" : review.paperName)
                                .font(.callout.weight(.medium))
                            Text("\(review.dateTaken.shortDate) · \(review.examType)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .platformGroupedListStyle()
        .navigationTitle("套卷复盘")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink {
                    ExamPaperReviewEditorView()
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
    }
}
