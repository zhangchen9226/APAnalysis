import Foundation

/// 组合根：按功能开关创建依赖，禁止各子系统直接散读 UserDefaults。
@MainActor
final class AppComposition: ObservableObject {
    enum AnalysisMode: Equatable {
        case legacy
        case v2
    }

    enum SourceTraceMode: Equatable {
        case legacy
        case shadow
        case v2
    }

    enum CapturePresentation: Equatable {
        case legacy
        case wizard
    }

    struct Dependencies {
        var settings: AppSettings

        static var live: Dependencies {
            Dependencies(settings: AppSettings())
        }
    }

    let flags: FeatureFlags
    let analysisMode: AnalysisMode
    let sourceTraceMode: SourceTraceMode
    let capturePresentation: CapturePresentation
    let analysisService: QuestionAnalysisProviding?
    let sourceTraceCoordinator: SourceTraceCoordinator?
    let gateway: SourceTraceGateway?

    init(flags: FeatureFlags, dependencies: Dependencies = .live) {
        self.flags = flags
        self.analysisMode = flags.analysisV2 ? .v2 : .legacy
        self.sourceTraceMode = flags.sourceTraceShadowMode
            ? .shadow
            : (flags.sourceTraceV2 ? .v2 : .legacy)
        self.capturePresentation = flags.captureFlowV2 ? .wizard : .legacy

        if flags.analysisV2 {
            let service = AnalysisService(client: dependencies.settings.makeDeepSeekService())
            self.analysisService = service
        } else {
            self.analysisService = LegacyAnalysisService()
        }

        let gateway = dependencies.settings.makeSourceTraceGateway()
        self.gateway = gateway
        self.sourceTraceCoordinator = SourceTraceCoordinator(
            traceRunner: gateway.map { gateway in { try await gateway.trace($0) } },
            featureFlags: flags
        )
    }
}
