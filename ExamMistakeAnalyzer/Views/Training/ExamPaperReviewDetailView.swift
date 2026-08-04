import SwiftUI

/// 套卷复盘详情：目标 vs 实际，指出准确率或速度需要关注的方向。
struct ExamPaperReviewDetailView: View {
    let review: ExamPaperReview

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                CardContainer {
                    let analysis = ExamPaperReviewAnalyzer.analyze(review)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(review.paperName.isEmpty ? "未命名套卷" : review.paperName)
                            .font(.headline)
                        HStack(spacing: 20) {
                            metric("正确率", "\(Int(analysis.accuracy * 100))%")
                            metric("总题数", "\(analysis.totalQuestions)")
                            metric("秒/题", String(format: "%.0f", analysis.secondsPerQuestion))
                        }
                        if review.nextAccuracyTarget > 0 {
                            Text("下套目标正确率 \(Int(review.nextAccuracyTarget * 100))%")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        focusHint(analysis)
                    }
                }
                CardContainer {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("错因分布").font(.subheadline.weight(.semibold))
                        causeRow("知识盲区", count: review.knowledgeGapCount, color: .red)
                        causeRow("方法不熟", count: review.methodUnfamiliarCount, color: .orange)
                        causeRow("粗心", count: review.carelessCount, color: .yellow)
                        causeRow("时间不足", count: review.timeShortageCount, color: .blue)
                    }
                }
            }
            .padding()
        }
        .navigationTitle("套卷详情")
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading) {
            Text(value)
                .font(.system(size: 26, weight: .bold, design: .rounded))
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func causeRow(_ title: String, count: Int, color: Color) -> some View {
        HStack {
            Text(title).font(.callout)
            Spacer()
            Text("\(count)").font(.callout.weight(.medium))
        }
    }

    private func focusHint(_ analysis: ExamPaperReviewAnalysis) -> some View {
        HStack {
            if analysis.accuracy < 0.7 {
                Text("重点：先提升正确率")
            } else if analysis.secondsPerQuestion > 60 {
                Text("重点：先压缩每题耗时")
            } else {
                Text("保持当前节奏")
            }
            Spacer()
        }
        .font(.callout.weight(.medium))
        .foregroundStyle(.blue)
    }
}
