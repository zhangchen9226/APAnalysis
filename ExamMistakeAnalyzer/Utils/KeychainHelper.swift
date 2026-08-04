import Foundation
import Security

/// 极简 Keychain 封装，用于安全保存 DeepSeek API Key。
enum KeychainHelper {
    private static let service = "com.zhangchen.apanalysis"

    @discardableResult
    static func save(_ value: String, for key: String) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }
        // 先删除已存在的
        delete(key)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    static func load(_ key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let value = String(data: data, encoding: .utf8) else {
            return nil
        }
        return value
    }

    @discardableResult
    static func delete(_ key: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        return SecItemDelete(query as CFDictionary) == errSecSuccess
    }
}

/// 可注入的 Keychain 存储协议（测试用 stub 替换）。
protocol KeychainStoring {
    @discardableResult
    func save(_ value: String, for key: String) -> Bool
    func load(_ key: String) -> String?
    @discardableResult
    func delete(_ key: String) -> Bool
}

/// 生产实现：包装 KeychainHelper。
struct KeychainStore: KeychainStoring {
    @discardableResult
    func save(_ value: String, for key: String) -> Bool {
        KeychainHelper.save(value, for: key)
    }

    func load(_ key: String) -> String? {
        KeychainHelper.load(key)
    }

    @discardableResult
    func delete(_ key: String) -> Bool {
        KeychainHelper.delete(key)
    }
}
