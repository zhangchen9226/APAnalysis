import Foundation
import Combine

/// 全局可观察的 iCloud 同步状态。App 启动时由 `ExamMistakeAnalyzerApp` 写入,
/// 设置页订阅展示,帮助用户直观判断「是不是真的在同步」。
final class CloudSyncStatus: ObservableObject {
    static let shared = CloudSyncStatus()

    enum Mode: String {
        case cloud = "iCloud 同步已启用"
        case localFallback = "本地存储（CloudKit 初始化失败）"
        case memoryFallback = "内存存储（持久化失败）"
        case unknown = "未知"
    }

    @Published var mode: Mode = .unknown
    @Published var containerID: String = ""
    @Published var lastError: String?

    private init() {}

    /// App 启动时调用,记录最终生效的模式
    func configure(mode: Mode, containerID: String = "", error: Error? = nil) {
        DispatchQueue.main.async {
            self.mode = mode
            self.containerID = containerID
            self.lastError = error?.localizedDescription
        }
    }
}
