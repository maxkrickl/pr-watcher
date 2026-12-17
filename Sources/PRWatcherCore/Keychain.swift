import Foundation
import Security

public enum Secret: String, Sendable {
    case githubToken = "github-token"
    /// Anyone holding the URL can post to the Teams channel, so it is treated like a password.
    case teamsWebhookURL = "teams-webhook-url"
}

public struct KeychainError: LocalizedError {
    let status: OSStatus

    public var errorDescription: String? {
        "Keychain error \(status): \(SecCopyErrorMessageString(status, nil) as String? ?? "unknown")"
    }
}

public enum Keychain {
    private static let service = "PRWatcher"

    public static func load(_ secret: Secret) -> String? {
        var query = baseQuery(secret)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func save(_ value: String, for secret: Secret) throws {
        try delete(secret)
        var attributes = baseQuery(secret)
        attributes[kSecValueData as String] = Data(value.utf8)
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    public static func delete(_ secret: Secret) throws {
        let status = SecItemDelete(baseQuery(secret) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status: status) }
    }

    private static func baseQuery(_ secret: Secret) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: secret.rawValue,
        ]
    }
}
