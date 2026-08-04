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
