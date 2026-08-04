import SwiftUI

/// 单题状态：识别 / 溯源 / AI 分析独立展示，只对有效题提供重试与取消。
struct QuestionDraftStatusView: View {
    @ObservedObject var draft: QuestionDraft
    let onRetryRecognition: () -> Void
    let onCancelAnalysis: () -> Void
    let onRetryAnalysis: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            recognitionRow
            sourceRow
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

    private var sourceRow: some View {
        HStack {
            Image(systemName: "doc.text.magnifyingglass")
                .foregroundStyle(sourceColor)
            Text(sourceText)
                .foregroundStyle(.secondary)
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

    private var sourceText: String {
        switch draft.sourceTraceResult.status {
        case .notApplicable: "溯源：不适用"
        case .pending: "溯源：等待中"
        case .tracing: "溯源：进行中"
        case .confirmed: "溯源：已核验"
        case .unconfirmed: "溯源：证据不足"
        case .missingConfiguration: "溯源：未配置"
        case .failed: "溯源：失败"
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

    private var sourceColor: Color {
        switch draft.sourceTraceResult.status {
        case .confirmed: .green
        case .failed: .red
        case .unconfirmed: .orange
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
