import Foundation
import Security

package struct PasswordStore {
    package struct Failure: LocalizedError {
        let status: OSStatus
        public var errorDescription: String? {
            SecCopyErrorMessageString(status, nil) as String? ?? "Keychain error \(status)"
        }
    }

    private let service: String

    package init(service: String = "Tilix") { self.service = service }

    package func save(account: String, password: String) throws {
        let query = item(account)
        let data = Data(password.utf8)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var added = query
            added[kSecValueData as String] = data
            let result = SecItemAdd(added as CFDictionary, nil)
            if result == errSecDuplicateItem {
                try check(SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary))
            } else {
                try check(result)
            }
        } else {
            try check(status)
        }
    }

    package func load(account: String) throws -> String? {
        var query = item(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        try check(status)
        return (result as? Data).flatMap { String(data: $0, encoding: .utf8) }
    }

    package func delete(account: String) throws {
        let status = SecItemDelete(item(account) as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }

    package func listAccounts() throws -> [String] {
        var query = item(nil)
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitAll
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        try check(status)
        let records = result as? [[String: Any]] ?? []
        return Set(records.compactMap { $0[kSecAttrAccount as String] as? String }).sorted()
    }

    private func item(_ account: String?) -> [String: Any] {
        var query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
        if let account { query[kSecAttrAccount as String] = account }
        return query
    }

    private func check(_ status: OSStatus) throws {
        if status != errSecSuccess { throw Failure(status: status) }
    }
}
