#if os(macOS)
import SwiftUI
import UniformTypeIdentifiers

/// 全局通知，菜单触发后由 DesktopMainView / 各视图监听。
extension Notification.Name {
    static let appCommandAddQuestion = Notification.Name("AppCommand.AddQuestion")
    static let appCommandShowSettings = Notification.Name("AppCommand.ShowSettings")
    static let appCommandImportJSON = Notification.Name("AppCommand.ImportJSON")
    static let appCommandExportJSON = Notification.Name("AppCommand.ExportJSON")
}

/// macOS 菜单栏命令：导入/导出 JSON、添加错题、打开设置。
struct AppCommands: Commands {
    var body: some Commands {
        // 文件菜单：新建 / 导入 / 导出
        CommandGroup(replacing: .newItem) {
            Button("添加错题") {
                NotificationCenter.default.post(name: .appCommandAddQuestion, object: nil)
            }
            .keyboardShortcut("n", modifiers: .command)

            Divider()

            Button("导入 JSON…") {
                handleImport()
            }
            .keyboardShortcut("i", modifiers: [.command, .shift])

            Button("导出 JSON…") {
                handleExport()
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
        }

        // 应用菜单：偏好设置
        CommandGroup(replacing: .appSettings) {
            Button("DeepSeek 设置…") {
                NotificationCenter.default.post(name: .appCommandShowSettings, object: nil)
            }
            .keyboardShortcut(",", modifiers: .command)
        }
    }

    /// 这两个动作不依赖具体视图，可在菜单层直接弹出系统面板。
    /// 走临时 ModelContainer 太脆弱，因此只发通知让 SettingsView 处理；
    /// 此处提供兜底实现：直接 NSOpenPanel/NSSavePanel + 写入临时文件，再发通知带 URL。
    private func handleImport() {
        if let url = MacFilePanels.pickFile(contentTypes: [.json]) {
            NotificationCenter.default.post(name: .appCommandImportJSON, object: url)
        }
    }

    private func handleExport() {
        // 真正的导出动作需要 modelContext，由 SettingsView 完成。这里只触发它跳转 + 提示。
        NotificationCenter.default.post(name: .appCommandShowSettings, object: nil)
        NotificationCenter.default.post(name: .appCommandExportJSON, object: nil)
    }
}
#endif
