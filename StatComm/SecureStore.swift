import Foundation
import Security

enum SecureStore {
    private static let service = "StatComm"
    private static let loginTokenAccount = "loginToken"

    static var loginToken: String? {
        get {
            if let token = read(account: loginTokenAccount) {
                return token
            }

            if let legacyToken = UserDefaults.standard.string(forKey: "loginToken") {
                save(legacyToken, account: loginTokenAccount)
                UserDefaults.standard.removeObject(forKey: "loginToken")
                return legacyToken
            }

            return nil
        }
        set {
            if let newValue = newValue {
                save(newValue, account: loginTokenAccount)
                UserDefaults.standard.removeObject(forKey: "loginToken")
            } else {
                delete(account: loginTokenAccount)
                UserDefaults.standard.removeObject(forKey: "loginToken")
            }
        }
    }

    static func clearSession() {
        loginToken = nil
    }

    @discardableResult
    private static func save(_ value: String, account: String) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]

        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecSuccess {
            return true
        }

        var newItem = query
        newItem[kSecValueData as String] = data
        newItem[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(newItem as CFDictionary, nil) == errSecSuccess
    }

    private static func read(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else {
            return nil
        }

        return String(data: data, encoding: .utf8)
    }

    private static func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        SecItemDelete(query as CFDictionary)
    }
}
