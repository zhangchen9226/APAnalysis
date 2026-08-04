import Foundation

// MARK: - 金标 JSON 加载

enum FixtureLoaderError: Error, Equatable {
    case missing(String)
}

/// 从测试 bundle 加载 Fixtures 下的 JSON 金标集。
final class FixtureLoader {
    /// 测试 target 没有 Resources 阶段（避免为此改动 project.pbxproj），
    /// 因此直接基于源文件路径定位 Fixtures 目录；#filePath 在编译期固化，不受运行目录影响。
    private static var fixturesDirectory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures", isDirectory: true)
    }

    static func decode<T: Decodable>(_ name: String) throws -> T {
        let url = fixturesDirectory.appendingPathComponent(name).appendingPathExtension("json")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw FixtureLoaderError.missing(name)
        }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(T.self, from: data)
    }
}

// MARK: - 固定日历与日期（北京时间，测试确定性）

extension Calendar {
    /// 北京时区的公历，所有测试使用同一实例避免时区抖动。
    static var beijingFixture: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        calendar.locale = Locale(identifier: "zh_CN")
        return calendar
    }
}

enum FixtureDates {
    /// 2026-08-04 10:00（北京时间）
    static let reference: Date = {
        let components = DateComponents(
            calendar: .beijingFixture,
            year: 2026, month: 8, day: 4, hour: 10, minute: 0
        )
        return components.date!
    }()
}

extension Date {
    static var fixture: Date { FixtureDates.reference }
}

// MARK: - 确定性 UUID

/// 顺序生成固定格式 UUID 的测试辅助，保证重放一致。
final class DeterministicUUIDGenerator {
    private var counter: UInt64 = 0

    func next() -> UUID {
        counter += 1
        return UUID(uuidString: String(format: "00000000-0000-0000-0000-%012llx", counter))!
    }
}

// MARK: - 网络与存储 spy

/// 记录请求并返回预设响应的 URLSession 传输 spy。
final class TransportSpy: @unchecked Sendable {
    private(set) var requests: [URLRequest] = []
    var handler: (URLRequest) throws -> (HTTPURLResponse, Data)

    init(
        requests: [URLRequest] = [],
        handler: @escaping (URLRequest) throws -> (HTTPURLResponse, Data) = { request in
            (HTTPURLResponse(
                url: request.url ?? URL(string: "https://fixture.local")!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!, Data())
        }
    ) {
        self.requests = requests
        self.handler = handler
    }

    func record(_ request: URLRequest) {
        requests.append(request)
    }
}

/// 内存键值存储 spy，模拟 UserDefaults 语义。
final class KeyValueStoreSpy {
    private var storage: [String: Any] = [:]

    func set(_ value: Any, forKey key: String) {
        storage[key] = value
    }

    func object(forKey key: String) -> Any? {
        storage[key]
    }

    func removeObject(forKey key: String) {
        storage.removeValue(forKey: key)
    }

    var snapshot: [String: Any] { storage }
}

// MARK: - 分析 V2 共享样本

extension AnalysisRequestMetadata {
    static var fixture: AnalysisRequestMetadata {
        AnalysisRequestMetadata(
            finishReason: "stop",
            promptTokens: 10,
            completionTokens: 20,
            requestID: "fixture-req",
            latencyMilliseconds: 5
        )
    }
}

extension AIAnalysisV2 {
    /// 共享的有效 V2 样本（与 AnalysisServiceTests 的 serviceFixture 一致）。
    static var fixture: AIAnalysisV2 { serviceFixture() }
}

// MARK: - 设置与 Keychain 测试辅助

extension UserDefaults {
    /// 每次调用返回全新的空 UserDefaults，避免测试间串数据。
    static var empty: UserDefaults {
        let name = "fixture-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }
}

final class KeychainStub: KeychainStoring {
    private var storage: [String: String] = [:]

    func save(_ value: String, for key: String) -> Bool {
        storage[key] = value
        return true
    }

    func load(_ key: String) -> String? {
        storage[key]
    }

    func delete(_ key: String) -> Bool {
        storage.removeValue(forKey: key) != nil
    }
}
