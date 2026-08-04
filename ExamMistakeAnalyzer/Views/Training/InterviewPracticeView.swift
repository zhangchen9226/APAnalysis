import SwiftUI

/// 面试练习：独立隐私边界——本地计时、题目、录音同意与自评量表；
/// 音频上传/转写/评分需要单独 opt-in、留存期与删除控制（本阶段不实现上传）。
struct InterviewPracticeView: View {
    @State private var prompt = "请介绍一个你成功协调多方利益的经历。"
    @State private var recordingConsent = false
    @State private var elapsedSeconds = 0
    @State private var isRunning = false
    @State private var selfReview = ""

    var body: some View {
        List {
            Section("题目") {
                Text(prompt).font(.callout)
            }
            Section("计时") {
                HStack {
                    Text("\(elapsedSeconds / 60):\(String(format: "%02d", elapsedSeconds % 60))")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                    Spacer()
                    Button(isRunning ? "暂停" : "开始") {
                        isRunning.toggle()
                    }
                    .buttonStyle(.bordered)
                }
            }
            Section("录音同意（本地）") {
                Toggle("同意在本机录制本次练习音频", isOn: $recordingConsent)
                Text("音频仅保存在本机；上传/转写/评分需单独授权、明确留存期与删除控制，本版本不提供上传。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("自评量表") {
                TextEditor(text: $selfReview)
                    .frame(minHeight: 100)
                Text("自评仅供个人复盘，AI 辅助反馈不代表官方评分。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .platformGroupedListStyle()
        .navigationTitle("面试练习")
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            guard isRunning else { return }
            elapsedSeconds += 1
        }
    }
}
