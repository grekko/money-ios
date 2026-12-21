import Foundation
import OSLog
import Security

/// The Widget token in the Keychain group the app and the Due soon widget share
/// (`rails-companion-ios/reference/native-api.md`, "The widget pattern"). After first unlock, this device only: the widget
/// refreshes while the iPhone is locked, and the item stays out of backups and iCloud Keychain.
enum WidgetKeychain {
    /// `$(AppIdentifierPrefix)de.grekko.money-ios.shared`, filled in by Xcode into both targets' Info.plist
    /// (key `KeychainAccessGroup`), so no team ID sits in the code.
    static let group = Bundle.main.object(forInfoDictionaryKey: "KeychainAccessGroup") as? String ?? ""
    static let service = "de.grekko.money-ios.widget"
    static let account = "api-token"

    /// What an earlier build stored: Money's Access service token, which no longer goes on the iPhone.
    private static let retiredAccounts = ["cf-access-client-id", "cf-access-client-secret"]

    static func token() -> String? {
        var query = query(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Update, else add. False when the Keychain refused.
    @discardableResult
    static func save(_ token: String) -> Bool {
        let attributes: [String: Any] = [kSecValueData as String: Data(token.utf8),
                                         kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var status = SecItemUpdate(query(account) as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query(account).merging(attributes) { $1 } as CFDictionary, nil)
        }
        if status != errSecSuccess {
            Logger(subsystem: "de.grekko.money-ios", category: "keychain").error("Keychain write failed: \(status)")
        }
        return status == errSecSuccess
    }

    /// At launch: delete the service token items an earlier build wrote (steuern-ios does the same).
    static func removeRetiredItems() {
        for account in retiredAccounts { SecItemDelete(query(account) as CFDictionary) }
    }

    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account,
         kSecAttrAccessGroup as String: group]
    }
}
