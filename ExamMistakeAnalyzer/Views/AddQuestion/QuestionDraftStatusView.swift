import SwiftUI

/// 单题前台状态：只展示当前可操作的识别和 AI 分析状态。
struct QuestionDraftStatusView: View {
    @ObservedObject var draft: QuestionDraft
    let onRetryRecognition: () -> Void
    let onCancelAnalysis: () -> Void
    let onRetryAnalysis: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            recognitionRow
            analysisRow
        }
        .font(.caption)
    }

    private var recognitionRow: some View {
        HStack {
            statusIcon(draft.recognitionState)
                .foregroundStyle(recognitionColor)
            Text(recognitionText)
                .foregroundStyle(.secondary)
            Spacer()
            if case .failed = draft.recognitionState, draft.validity == .valid {
                Button("重试识别", action: onRetryRecognition)
            }
        }
    }

    private var analysisRow: some View {
        HStack {
            Image(systemName: analysisIcon)
                .foregroundStyle(analysisColor)
            Text(analysisText)
                .foregroundStyle(.secondary)
            Spacer()
            if draft.validity == .valid {
                switch draft.analysisJobState {
                case .running, .queued:
                    Button("取消分析", action: onCancelAnalysis)
                case .failed:
                    Button("重试分析", action: onRetryAnalysis)
                default:
                    EmptyView()
                }
            }
        }
    }

    private var recognitionText: String {
        switch draft.recognitionState {
        case .pending: "识别：等待中"
        case .recognizing: "识别：进行中"
        case .recognized: "识别：完成"
        case .failed(let message): "识别：\(message)"
        }
    }

    private var analysisText: String {
        switch draft.analysisJobState {
        case .none: "分析：未开始"
        case .queued: "分析：排队中"
        case .running: "分析：进行中"
        case .succeeded: "分析：完成"
        case .degraded: "分析：部分完成"
        case .failed: "分析：失败"
        case .cancelled: "分析：已取消"
        }
    }

    private var analysisIcon: String {
        switch draft.analysisJobState {
        case .running, .queued: "ellipsis.circle"
        case .succeeded: "checkmark.circle.fill"
        case .failed: "exclamationmark.triangle.fill"
        case .cancelled: "minus.circle"
        default: "sparkles"
        }
    }

    private var analysisColor: Color {
        switch draft.analysisJobState {
        case .succeeded: .green
        case .failed: .red
        case .queued, .running: .blue
        case .cancelled: .gray
        default: .secondary
        }
    }

    private func statusIcon(_ state: RecognitionState) -> some View {
        switch state {
        case .pending:
            return Image(systemName: "clock")
        case .recognizing:
            return Image(systemName: "ellipsis.circle")
        case .recognized:
            return Image(systemName: "checkmark.circle.fill")
        case .failed:
            return Image(systemName: "exclamationmark.triangle.fill")
        }
    }

    private var recognitionColor: Color {
        switch draft.recognitionState {
        case .recognized: .green
        case .failed: .red
        case .recognizing: .blue
        case .pending: .secondary
        }
    }
}
