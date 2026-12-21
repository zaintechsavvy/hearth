import Foundation
import Security

/// The session token, readable after first unlock so a wall iPad reconnects after a reboot before anyone unlocks it.
/// It is kept under the app group so the notification service can fetch camera stills with it too.
enum Keychain {
    private static let service = "com.zaintechsavvy.hearth"
    private static let account = "session"

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    static func token() -> String? { read(query) }

    static func save(_ token: String) {
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = Data(token.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        item[kSecAttrAccessGroup as String] = AppGroup.id
        SecItemAdd(item as CFDictionary, nil)
    }

    /// Moves a token saved before the app group existed into it.
    static func share() {
        var shared = query
        shared[kSecAttrAccessGroup as String] = AppGroup.id
        if read(shared) == nil, let token = token() { save(token) }
    }

    static func clear() {
        SecItemDelete(query as CFDictionary)
    }

    private static func read(_ query: [String: Any]) -> String? {
        var query = query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
