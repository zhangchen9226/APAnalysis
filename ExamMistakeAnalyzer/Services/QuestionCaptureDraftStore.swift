import Foundation

/// 录题草稿快照。图片单独保存在 Application Support，JSON 只保存字段和图片引用。
struct QuestionCaptureDraftSnapshot: Codable {
    struct Step: Codable {
        enum Kind: String, Codable {
            case importStep
            case answer
            case verify
            case save
        }

        var kind: Kind
        var index: Int?
    }

    struct Item: Codable {
        var id: UUID
        var hasImage: Bool
        var ocrRawText: String
        var questionStem: String
        var optionA: String
        var optionB: String
        var optionC: String
        var optionD: String
        var optionE: String
        var questionType: QuestionType
        var correctAnswer: String
        var userAnswer: String
        var userReason: String
        var difficulty: Int
        var tags: [String]
        var recognitionStatus: String
        var recognitionError: String?
        var questionSubtype: QuestionSubtype?
        var sourceTraceResult: SourceTraceResult
    }

    var schemaVersion = 1
    var savedAt = Date()
    var step: Step
    var items: [Item]
}

/// 当前录题会话的本地文件仓库，不与正式错题图片混用。
final class QuestionCaptureDraftStore {
    static let shared = QuestionCaptureDraftStore()

    private let fileManager: FileManager
    private let directoryURL: URL
    private let snapshotURL: URL

    init(fileManager: FileManager = .default, baseURL: URL? = nil) {
        self.fileManager = fileManager
        let base = baseURL
            ?? (try? fileManager.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            ))
            ?? fileManager.temporaryDirectory
        directoryURL = base.appendingPathComponent("QuestionCaptureDraft", isDirectory: true)
        snapshotURL = directoryURL.appendingPathComponent("current.json")
        try? fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    }

    func saveImage(_ image: PlatformImage, id: UUID) {
        guard let data = PlatformImageBridge.jpegData(image, compressionQuality: 0.78) else { return }
        try? data.write(to: imageURL(for: id), options: .atomic)
    }

    func loadImage(id: UUID) -> PlatformImage? {
        guard let data = try? Data(contentsOf: imageURL(for: id)) else { return nil }
        return PlatformImageBridge.image(from: data)
    }

    func save(_ snapshot: QuestionCaptureDraftSnapshot) throws {
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(snapshot)
        try data.write(to: snapshotURL, options: .atomic)
    }

    func load() -> QuestionCaptureDraftSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let snapshot = try? decoder.decode(QuestionCaptureDraftSnapshot.self, from: data),
              snapshot.schemaVersion == 1,
              !snapshot.items.isEmpty else {
            return nil
        }
        return snapshot
    }

    func clear() {
        try? fileManager.removeItem(at: directoryURL)
        try? fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    }

    func pruneImages(keeping ids: Set<UUID>) {
        guard let files = try? fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: nil
        ) else { return }
        let retainedNames = Set(ids.map { "\($0.uuidString).jpg" })
        for file in files where file.pathExtension.lowercased() == "jpg"
            && !retainedNames.contains(file.lastPathComponent) {
            try? fileManager.removeItem(at: file)
        }
    }

    private func imageURL(for id: UUID) -> URL {
        directoryURL.appendingPathComponent("\(id.uuidString).jpg")
    }
}
