import Foundation
import Security

enum KeychainHelper {
    private static let service = "com.pacesync.app"
    
    private enum Keys {
        static let accessToken = "spotify_access_token"
        static let refreshToken = "spotify_refresh_token"
        static let userId = "spotify_user_id"
        static let displayName = "spotify_display_name"
    }
    
    // MARK: - Access Token
    
    static func saveAccessToken(_ token: String) {
        save(key: Keys.accessToken, value: token)
    }
    
    static func getAccessToken() -> String? {
        return get(key: Keys.accessToken)
    }
    
    // MARK: - Refresh Token
    
    static func saveRefreshToken(_ token: String) {
        save(key: Keys.refreshToken, value: token)
    }
    
    static func getRefreshToken() -> String? {
        return get(key: Keys.refreshToken)
    }
    
    // MARK: - User ID
    
    static func saveUserId(_ userId: String) {
        save(key: Keys.userId, value: userId)
    }
    
    static func getUserId() -> String? {
        return get(key: Keys.userId)
    }
    
    // MARK: - Display Name
    
    static func saveDisplayName(_ name: String) {
        save(key: Keys.displayName, value: name)
    }
    
    static func getDisplayName() -> String? {
        return get(key: Keys.displayName)
    }
    
    // MARK: - Clear All
    
    static func clearAll() {
        delete(key: Keys.accessToken)
        delete(key: Keys.refreshToken)
        delete(key: Keys.userId)
        delete(key: Keys.displayName)
    }
    
    // MARK: - Private Helpers
    
    private static func save(key: String, value: String) {
        guard let data = value.data(using: .utf8) else { return }
        
        // Delete existing item first
        delete(key: key)
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        
        let status = SecItemAdd(query as CFDictionary, nil)
        
        if status != errSecSuccess {
            print("⚠️ Keychain save error for \(key): \(status)")
        }
    }
    
    private static func get(key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        guard status == errSecSuccess,
              let data = result as? Data,
              let string = String(data: data, encoding: .utf8) else {
            return nil
        }
        
        return string
    }
    
    private static func delete(key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        
        SecItemDelete(query as CFDictionary)
    }
}
