import Foundation

/// 错题图片的本地文件存储。
/// - 图片放在 Application Support/QuestionImages/<uuid>.jpg，不进 iCloud（避免占用云配额）；
/// - SwiftData 只存文件名（小字符串）走 CloudKit 同步；
/// - 跨设备同步时，没有原始图片的设备上 `loadData(named:)` 返回 nil，由 UI 显示占位。
///
/// 同步预留：将来如要把图片也同步，可以在 `save` 时额外构造 CKAsset 并写入 CloudKit Private DB，
/// 在 `load` 时按需 fetch；接口保持不变，只换实现。
final class ImageFileStorage {
    static let shared = ImageFileStorage()

    private let directoryURL: URL
    private let fileManager = FileManager.default

    private init() {
        let base = (try? fileManager.url(for: .applicationSupportDirectory,
                                         in: .userDomainMask,
                                         appropriateFor: nil,
                                         create: true))
            ?? fileManager.temporaryDirectory
        directoryURL = base.appendingPathComponent("QuestionImages", isDirectory: true)
        try? fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    }

    /// 保存图片字节，返回生成的文件名（仅文件名，不含路径）。
    @discardableResult
    func save(data: Data, suggestedName: String? = nil) -> String? {
        let name = suggestedName ?? "\(UUID().uuidString).jpg"
        let url = directoryURL.appendingPathComponent(name)
        do {
            try data.write(to: url, options: .atomic)
            return name
        } catch {
            print("⚠️ ImageFileStorage save error: \(error)")
            return nil
        }
    }

    /// 按文件名读取图片字节，找不到返回 nil。
    func loadData(named name: String) -> Data? {
        let url = directoryURL.appendingPathComponent(name)
        return try? Data(contentsOf: url)
    }

    /// 删除文件
    @discardableResult
    func delete(named name: String) -> Bool {
        let url = directoryURL.appendingPathComponent(name)
        do {
            try fileManager.removeItem(at: url)
            return true
        } catch {
            return false
        }
    }

    /// 用于导出/导入时获取实际路径
    func fileURL(for name: String) -> URL {
        directoryURL.appendingPathComponent(name)
    }
}
