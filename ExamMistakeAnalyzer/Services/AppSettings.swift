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
    }

    @Published var apiKey: String {
        didSet { KeychainHelper.save(apiKey, for: Keys.apiKey) }
    }
    @Published var modelName: String {
        didSet { UserDefaults.standard.set(modelName, forKey: Keys.model) }
    }
    /// 用于图片 OCR 的多模态模型
    @Published var visionModel: String {
        didSet { UserDefaults.standard.set(visionModel, forKey: Keys.visionModel) }
    }
    @Published var baseURL: String {
        didSet { UserDefaults.standard.set(baseURL, forKey: Keys.baseURL) }
    }
    @Published var baiduSearchAPIKey: String {
        didSet { KeychainHelper.save(baiduSearchAPIKey, for: Keys.baiduSearchAPIKey) }
    }

    init() {
        self.apiKey = KeychainHelper.load(Keys.apiKey) ?? ""
        self.modelName = UserDefaults.standard.string(forKey: Keys.model) ?? "deepseek-chat"
        self.visionModel = UserDefaults.standard.string(forKey: Keys.visionModel) ?? "deepseek-v4-flash"
        self.baseURL = UserDefaults.standard.string(forKey: Keys.baseURL)
            ?? "https://api.deepseek.com/v1/chat/completions"
        self.baiduSearchAPIKey = KeychainHelper.load(Keys.baiduSearchAPIKey) ?? ""
    }

    var hasAPIKey: Bool {
        !apiKey.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var hasBaiduSearchAPIKey: Bool {
        !baiduSearchAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
}
