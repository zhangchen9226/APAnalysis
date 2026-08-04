import Foundation
import Combine

/// 设置页逻辑：导出 / 导入 / 清空数据。API Key 等配置由 AppSettings 负责。
@MainActor
final class SettingsViewModel: ObservableObject {
    @Published var infoMessage: String?
    @Published var errorMessage: String?
    @Published var exportedFileURL: URL?
    @Published var showShareSheet = false

    func exportData(using exporter: ExportImportService) {
        do {
            let url = try exporter.exportBackupV2ToFile()
            exportedFileURL = url
            showShareSheet = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func importData(from url: URL, using exporter: ExportImportService) {
        do {
            let added = try exporter.importFromFile(url)
            infoMessage = "备份已合并，新增 \(added) 条错题；申论、学习事件、套卷与离线进度已同步恢复。"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func clearAll(using storage: StorageService) {
        do {
            try storage.deleteAllData()
            infoMessage = "已清空全部本地学习数据"
        } catch {
            errorMessage = "清空失败：\(error.localizedDescription)"
        }
    }
}
