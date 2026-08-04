import Foundation
import Combine

/// 全局配置：API Key（Keychain）+ 模型名/接口地址（UserDefaults）。
/// 注入到环境中供各处读取，保证 API Key 永不硬编码。
final class AppSettings: ObservableObject {

    private enum Keys {
        static let apiKey = "deepseek_api_key"
        static let model = "deepseek_model"
        static let visionModel = "deepseek_vision_model"
        static let baseURL = "deepseek_base_url"
        static let baiduSearchAPIKey = "baidu_search_api_key"
        static let themePreference = "app_theme_preference"
        static let sourceTraceServiceBaseURL = "source_trace_service_base_url"
        static let sourceTraceServiceToken = "source_trace_service_token"
        static let examDate = "study_exam_date"
        static let dailyStudyMinutes = "study_daily_minutes"
    }

    private let defaults: UserDefaults
    private let keychain: KeychainStoring

    @Published var apiKey: String {
        didSet { keychain.save(apiKey, for: Keys.apiKey) }
    }
    @Published var modelName: String {
        didSet { defaults.set(modelName, forKey: Keys.model) }
    }
    /// 用于图片 OCR 的多模态模型
    @Published var visionModel: String {
        didSet { defaults.set(visionModel, forKey: Keys.visionModel) }
    }
    @Published var baseURL: String {
        didSet { defaults.set(baseURL, forKey: Keys.baseURL) }
    }
    @Published var baiduSearchAPIKey: String {
        didSet { keychain.save(baiduSearchAPIKey, for: Keys.baiduSearchAPIKey) }
    }
    /// 受控溯源服务地址（UserDefaults）。
    @Published var sourceTraceServiceBaseURL: String {
        didSet { defaults.set(sourceTraceServiceBaseURL, forKey: Keys.sourceTraceServiceBaseURL) }
    }
    /// 每用户/每安装的短期溯源服务令牌（Keychain），绝不编译进 App。
    @Published var sourceTraceServiceToken: String {
        didSet { keychain.save(sourceTraceServiceToken, for: Keys.sourceTraceServiceToken) }
    }
    /// 外观偏好：新装默认明亮。
    @Published var themePreference: AppThemePreference {
        didSet { defaults.set(themePreference.rawValue, forKey: Keys.themePreference) }
    }
    @Published var examDate: Date? {
        didSet {
            if let examDate {
                defaults.set(examDate.timeIntervalSince1970, forKey: Keys.examDate)
            } else {
                defaults.removeObject(forKey: Keys.examDate)
            }
        }
    }
    @Published var dailyStudyMinutes: Int {
        didSet { defaults.set(dailyStudyMinutes, forKey: Keys.dailyStudyMinutes) }
    }

    init(defaults: UserDefaults = .standard, keychain: KeychainStoring = KeychainStore()) {
        self.defaults = defaults
        self.keychain = keychain
        self.apiKey = keychain.load(Keys.apiKey) ?? ""
        self.modelName = defaults.string(forKey: Keys.model) ?? "deepseek-chat"
        self.visionModel = defaults.string(forKey: Keys.visionModel) ?? "deepseek-v4-flash"
        self.baseURL = defaults.string(forKey: Keys.baseURL)
            ?? "https://api.deepseek.com/v1/chat/completions"
        self.baiduSearchAPIKey = keychain.load(Keys.baiduSearchAPIKey) ?? ""
        self.sourceTraceServiceBaseURL = defaults.string(forKey: Keys.sourceTraceServiceBaseURL)
            ?? "https://source-trace.example.com"
        self.sourceTraceServiceToken = keychain.load(Keys.sourceTraceServiceToken) ?? ""
        self.themePreference = defaults.string(forKey: Keys.themePreference)
            .flatMap(AppThemePreference.init(rawValue:)) ?? .light
        let storedExamDate = defaults.object(forKey: Keys.examDate) as? TimeInterval
        self.examDate = storedExamDate.map { Date(timeIntervalSince1970: $0) }
        self.dailyStudyMinutes = defaults.object(forKey: Keys.dailyStudyMinutes) as? Int ?? 45
    }

    var hasAPIKey: Bool {
        !apiKey.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var hasBaiduSearchAPIKey: Bool {
        !baiduSearchAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var hasSourceTraceServiceToken: Bool {
        !sourceTraceServiceToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 根据当前配置构造一个 DeepSeek 客户端
    func makeDeepSeekService() -> DeepSeekService {
        DeepSeekService(apiKey: apiKey, model: modelName, baseURL: baseURL)
    }

    func makeBaiduWebSearchService() -> BaiduWebSearchService {
        BaiduWebSearchService(apiKey: baiduSearchAPIKey)
    }

    func makeSourceTracingService() -> SourceTracingService {
        SourceTracingService(
            searchService: makeBaiduWebSearchService(),
            deepSeekService: makeDeepSeekService()
        )
    }

    /// 构造溯源网关：HTTPS 校验（Debug 允许 localhost HTTP），25s 资源超时。
    func makeSourceTraceGateway() -> SourceTraceGateway? {
        guard let url = URL(string: sourceTraceServiceBaseURL) else { return nil }
        let scheme = url.scheme?.lowercased()
        let host = url.host?.lowercased() ?? ""
        let isLocalhost = (host == "localhost" || host == "127.0.0.1")
        #if DEBUG
        let allowed = scheme == "https" || (scheme == "http" && isLocalhost)
        #else
        let allowed = scheme == "https"
        #endif
        guard allowed, hasSourceTraceServiceToken else { return nil }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 25
        configuration.timeoutIntervalForResource = 25
        configuration.httpMaximumConnectionsPerHost = 2
        return SourceTraceGateway(
            baseURL: url,
            token: sourceTraceServiceToken,
            session: URLSession(configuration: configuration)
        )
    }
}
