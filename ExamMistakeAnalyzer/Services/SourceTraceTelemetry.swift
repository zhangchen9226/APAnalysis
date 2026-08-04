import Foundation

/// 脱敏溯源遥测：只上报状态、计数与耗时桶，绝不包含题干、密钥或正文。
struct SourceTraceTelemetryEvent: Codable, Equatable {
    var schemaVersion: Int = 1
    var resolution: String?
    var v1Status: String?
    var selectedURLsAgree: Bool?
    var latencyBucketMS: Int
    var failureCode: String?
    var candidateCount: Int

    /// 从溯源产物构造脱敏事件；只读取白名单字段。
    static func make(
        from artifact: SourceTraceArtifactV2,
        v1Status: String? = nil,
        selectedURLsAgree: Bool? = nil,
        latencyMilliseconds: Int = 0,
        failureCode: String? = nil
    ) -> SourceTraceTelemetryEvent {
        SourceTraceTelemetryEvent(
            resolution: artifact.decision.resolution.rawValue,
            v1Status: v1Status,
            selectedURLsAgree: selectedURLsAgree,
            latencyBucketMS: latencyBucket(from: latencyMilliseconds),
            failureCode: failureCode,
            candidateCount: artifact.candidates.count
        )
    }

    /// 技术失败遥测（不需要产物）。
    static func failure(
        v1Status: String? = nil,
        failureCode: String,
        latencyMilliseconds: Int = 0
    ) -> SourceTraceTelemetryEvent {
        SourceTraceTelemetryEvent(
            resolution: nil,
            v1Status: v1Status,
            selectedURLsAgree: nil,
            latencyBucketMS: latencyBucket(from: latencyMilliseconds),
            failureCode: failureCode,
            candidateCount: 0
        )
    }

    private static func latencyBucket(from milliseconds: Int) -> Int {
        switch milliseconds {
        case ..<1_000: 1_000
        case ..<3_000: 3_000
        case ..<6_000: 6_000
        case ..<15_000: 15_000
        default: 20_000
        }
    }
}

/// 有界本地影子指标仓库；事件本身已脱敏，不保存题干、查询、URL 或正文。
@MainActor
final class SourceTraceTelemetryStore {
    static let shared = SourceTraceTelemetryStore()

    private let defaults: UserDefaults
    private let key = "source_trace_shadow_metrics_v1"
    private let maximumEvents = 500

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func record(_ event: SourceTraceTelemetryEvent) {
        var events = load()
        events.append(event)
        if events.count > maximumEvents {
            events.removeFirst(events.count - maximumEvents)
        }
        if let data = try? JSONEncoder().encode(events) {
            defaults.set(data, forKey: key)
        }
    }

    func load() -> [SourceTraceTelemetryEvent] {
        guard let data = defaults.data(forKey: key),
              let events = try? JSONDecoder().decode([SourceTraceTelemetryEvent].self, from: data) else {
            return []
        }
        return events
    }
}
