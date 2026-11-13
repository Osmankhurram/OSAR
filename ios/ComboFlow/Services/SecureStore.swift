import Foundation
import Security

/// Device-only Keychain entries cannot migrate through iCloud or a device backup.
enum SecureStore {
    private static let service = "com.comboflow.credentials"
    static func read(_ key: String) -> Data? {
        var query = base(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }
    static func write(_ data: Data, key: String) throws {
        let query = base(key)
        let attrs: [String: Any] = [kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let result = SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
        if result == errSecItemNotFound {
            var entry = query
            attrs.forEach { entry[$0.key] = $0.value }
            let added = SecItemAdd(entry as CFDictionary, nil)
            guard added == errSecSuccess else { throw KeychainError(status: added) }
        } else if result != errSecSuccess { throw KeychainError(status: result) }
    }
    static func delete(_ key: String) { SecItemDelete(base(key) as CFDictionary) }
    private static func base(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key]
    }
    struct KeychainError: LocalizedError {
        let status: OSStatus
        var errorDescription: String? { "Couldn't securely save your session. Unlock your phone and try again." }
    }
}
