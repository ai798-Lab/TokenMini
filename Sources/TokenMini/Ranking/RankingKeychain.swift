import Foundation
import LocalAuthentication
import Security

/// 排行榜会话只保存在本机钥匙串，不写 UserDefaults、文件或日志。
/// 读取一律采用静默策略（interactionNotAllowed + UISkip），绝不在后台或启动时弹出系统密码框；
/// 写入先删旧再建，确保只保留单条 `session` 记录且不继承旧签名的过期 ACL。
enum RankingKeychain {
    struct Session: Codable, Equatable, Sendable {
        let accessToken: String?
        let refreshToken: String?
    }

    enum Token: String {
        case access = "access-token"
        case refresh = "refresh-token"
    }

    private static let service = "com.liangheping.macpulse.ranking"
    private static let sessionAccount = "session"

    static func loadSession() -> Session? {
        if let data = readRawData(account: sessionAccount),
           let decoded = try? JSONDecoder().decode(Session.self, from: data),
           (decoded.accessToken?.isEmpty == false || decoded.refreshToken?.isEmpty == false) {
            return decoded
        }
        // 静默兼容老版本拆分的双条目，遇到 ACL 不匹配直接跳过，绝不弹窗。
        let legacyAccess = load(.access)
        let legacyRefresh = load(.refresh)
        guard legacyAccess != nil || legacyRefresh != nil else { return nil }
        return Session(accessToken: legacyAccess, refreshToken: legacyRefresh)
    }

    static func saveSession(access: String, refresh: String?) throws {
        let payload = Session(
            accessToken: access,
            refreshToken: (refresh?.isEmpty == false) ? refresh : nil
        )
        guard let data = try? JSONEncoder().encode(payload) else { throw Error.encoding }
        // 先清理整组旧条目（含历史双条目），再用当前签名身份新建单条记录，不留旧版 ACL。
        clear()
        var item = baseQuery(account: sessionAccount)
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let added = SecItemAdd(item as CFDictionary, nil)
        guard added == errSecSuccess else { throw Error.status(added) }
    }

    static func load(_ token: Token) -> String? {
        guard let data = readRawData(account: token.rawValue),
              let value = String(data: data, encoding: .utf8),
              !value.isEmpty else { return nil }
        return value
    }

    static func clear() {
        SecItemDelete([
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
        ] as CFDictionary)
    }

    private static func readRawData(account: String) -> Data? {
        var query = baseQuery(account: account)
        let context = LAContext()
        context.interactionNotAllowed = true
        query[kSecUseAuthenticationContext as String] = context
        // 第二层静默保护，确保传统“登录”钥匙串 ACL 不匹配时也绝不弹系统密码框。
        query[kSecUseAuthenticationUI as String] = kSecUseAuthenticationUISkip
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return data
    }

    private static func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false,
        ]
    }

    enum Error: Swift.Error {
        case encoding
        case status(OSStatus)
    }
}
