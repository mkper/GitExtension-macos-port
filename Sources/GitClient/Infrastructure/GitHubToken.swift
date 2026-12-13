import Foundation
import GitCore
import Security

enum GitHubToken {
    private static func identity(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: account == "api.github.com" ? "local.gitclient.macos.github" : "local.gitclient.macos.commit-checks",
         kSecAttrAccount as String: account]
    }

    @concurrent static func read(account: String = "api.github.com") async throws -> String? {
        var request = identity(account)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        try check(status)
        return (result as? Data).flatMap { String(data: $0, encoding: .utf8) }
    }

    @concurrent static func write(_ value: String, account: String = "api.github.com") async throws {
        let attributes = [kSecValueData as String: Data(value.utf8)]
        let identity = identity(account)
        let updated = SecItemUpdate(identity as CFDictionary, attributes as CFDictionary)
        if updated == errSecItemNotFound {
            try check(SecItemAdd(identity.merging(attributes) { _, newer in newer } as CFDictionary, nil))
        } else {
            try check(updated)
        }
    }

    @concurrent static func remove(account: String = "api.github.com") async throws {
        let status = SecItemDelete(identity(account) as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }

    private static func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else {
            if let message = SecCopyErrorMessageString(status, nil) {
                throw GitError(message as String)
            }
            throw GitError(localized: "Связка ключей · \(String(status))")
        }
    }
}
