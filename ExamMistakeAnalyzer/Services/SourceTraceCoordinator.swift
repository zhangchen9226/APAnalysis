import Foundation
import CryptoKit

/// 来源溯源 V2 编排：持久化、技术失败隔离、影子运行与展示状态。
@MainActor
final class SourceTraceCoordinator {
    enum Mode: Equatable {
        case legacy
        case shadow
        case v2
    }

    enum PresentationState: Equatable {
        case idle
        case tracing
        case evidenceReady
        case legacyConfirmed
        case technicalFailure
        case missingConfiguration
    }

    typealias TraceRunner = (SourceTraceGatewayRequest) async throws -> SourceTraceArtifactV2
    typealias ShadowComparisonHandler = (SourceTraceTelemetryEvent) -> Void

    private let traceRunner: TraceRunner?
    private let featureFlags: FeatureFlags
    private let telemetry: ShadowComparisonHandler?
    private let capturedResult: Result<SourceTraceArtifactV2, SourceTraceGatewayError>?
    let mode: Mode

    init(
        traceRunner: TraceRunner? = nil,
        featureFlags: FeatureFlags = FeatureFlags(),
        telemetry: ShadowComparisonHandler? = nil,
        capturedResult: Result<SourceTraceArtifactV2, SourceTraceGatewayError>? = nil
    ) {
        self.traceRunner = traceRunner
        self.featureFlags = featureFlags
        self.telemetry = telemetry
        self.capturedResult = capturedResult
        self.mode = featureFlags.sourceTraceShadowMode
            ? .shadow
            : (featureFlags.sourceTraceV2 ? .v2 : .legacy)
    }

    /// 测试夹具用：直接由结果推导展示状态。
    var presentationState: PresentationState {
        guard let capturedResult else { return .idle }
        switch capturedResult {
        case .success:
            return .evidenceReady
        case .failure(.missingToken), .failure(.invalidURL):
            return .missingConfiguration
        case .failure:
            return .technicalFailure
        }
    }

    /// 依据记录当前状态推导展示状态（技术失败绝不伪装成 unconfirmed）。
    func presentationState(for record: QuestionRecord) -> PresentationState {
        if record.sourceTraceV2Artifact != nil {
            return .evidenceReady
        }
        switch record.sourceTraceResult.status {
        case .confirmed:
            return .legacyConfirmed
        case .failed:
            return .technicalFailure
        default:
            return .idle
        }
    }

    /// 执行 V2 溯源并持久化（失败保留旧结果，绝不覆盖）。
    func trace(record: QuestionRecord) async -> PresentationState {
        guard let runner = traceRunner else {
            return .missingConfiguration
        }
        let request = makeRequest(for: record)
        do {
            let artifact = try await runner(request)
            try record.applySourceTraceV2(artifact)
            return .evidenceReady
        } catch let error as SourceTraceGatewayError {
            return mapFailure(error)
        } catch {
            return .technicalFailure
        }
    }

    /// 影子运行：V2 结果只用于脱敏对比，绝不写入记录或覆盖可见的 V1 结果。
    func runShadow(on record: QuestionRecord) async {
        guard let runner = traceRunner else { return }
        let request = makeRequest(for: record)
        let v1Status = record.sourceTraceResult.status.rawValue
        let startedAt = Date()
        do {
            let artifact = try await runner(request)
            telemetry?(SourceTraceTelemetryEvent.make(
                from: artifact,
                v1Status: v1Status,
                selectedURLsAgree: selectedURLsAgree(v1: record.sourceTraceResult.sourceURL, artifact: artifact),
                latencyMilliseconds: Int(Date().timeIntervalSince(startedAt) * 1_000),
                failureCode: nil
            ))
        } catch let error as SourceTraceGatewayError {
            telemetry?(.failure(
                v1Status: v1Status,
                failureCode: failureCode(error),
                latencyMilliseconds: Int(Date().timeIntervalSince(startedAt) * 1_000)
            ))
        } catch {
            telemetry?(.failure(
                v1Status: v1Status,
                failureCode: "unknown",
                latencyMilliseconds: Int(Date().timeIntervalSince(startedAt) * 1_000)
            ))
        }
    }

    /// 题干已变化时旧产物不可复用。
    static func canReuseV2Artifact(for record: QuestionRecord) -> Bool {
        guard let artifact = record.sourceTraceV2Artifact else { return false }
        let current = SourceTraceGatewayRequest.make(
            stem: record.questionStem.isEmpty ? record.ocrRawText : record.questionStem,
            options: record.options.map(\.text),
            correctAnswer: record.correctAnswer
        )
        return artifact.stemHash == current.stemHash
    }

    // MARK: - 私有

    private func makeRequest(for record: QuestionRecord) -> SourceTraceGatewayRequest {
        SourceTraceGatewayRequest.make(
            stem: record.questionStem.isEmpty ? record.ocrRawText : record.questionStem,
            options: record.options.map(\.text),
            correctAnswer: record.correctAnswer
        )
    }

    private func selectedURLsAgree(v1: String, artifact: SourceTraceArtifactV2) -> Bool? {
        guard let id = artifact.decision.selectedCandidateID,
              let candidate = artifact.candidates.first(where: { $0.id == id }) else {
            return nil
        }
        let v2 = candidate.finalURL ?? candidate.url
        guard let a = SourceCandidateMerger.normalizedURL(v1),
              let b = SourceCandidateMerger.normalizedURL(v2) else {
            return nil
        }
        return a == b
    }

    private func mapFailure(_ error: SourceTraceGatewayError) -> PresentationState {
        switch error {
        case .missingToken, .invalidURL:
            return .missingConfiguration
        default:
            return .technicalFailure
        }
    }

    private func failureCode(_ error: SourceTraceGatewayError) -> String {
        switch error {
        case .missingToken: "missingToken"
        case .invalidURL: "invalidURL"
        case .httpStatus(let code): "http\(code)"
        case .unauthorized: "unauthorized"
        case .unprocessable: "unprocessable"
        case .rateLimited: "rateLimited"
        case .serviceUnavailable: "serviceUnavailable"
        case .providerUnavailable: "providerUnavailable"
        case .timeout: "timeout"
        case .decodingFailed: "decodingFailed"
        case .oversizedResponse: "oversizedResponse"
        case .invalidArtifact: "invalidArtifact"
        case .unknownSchema: "unknownSchema"
        }
    }
}
