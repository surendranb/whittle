import Foundation
import Security
import WhittleCore

enum KeychainStore {
    private static let service = "com.surendran.whittle"
    private static let legacyService = "com.surendran.culler"
    private static let account = "aistudio-api-key"

    struct Failure: LocalizedError {
        let status: OSStatus
        var errorDescription: String? {
            "Keychain access failed (\(status)). Check Whittle's access in Keychain Access and try again."
        }
    }

    private static func query(service: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    static var exists: Bool {
        [service, legacyService].contains { service in
            var request = query(service: service)
            request[kSecReturnAttributes as String] = true
            request[kSecUseAuthenticationUI as String] = kSecUseAuthenticationUIFail
            let status = SecItemCopyMatching(request as CFDictionary, nil)
            return status == errSecSuccess || status == errSecInteractionNotAllowed
        }
    }

    static func save(_ value: String) throws {
        let key = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw DecisionError.missingKey }
        let attributes: [String: Any] = [
            kSecValueData as String: Data(key.utf8),
            kSecAttrLabel as String: "Whittle — Google AI Studio key",
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var status = SecItemUpdate(query(service: service) as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query(service: service).merging(attributes) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Failure(status: status) }
    }

    static func load() throws -> String? {
        for source in [service, legacyService] {
            var request = query(service: source)
            request[kSecReturnData as String] = true
            request[kSecMatchLimit as String] = kSecMatchLimitOne
            var item: CFTypeRef?
            let status = SecItemCopyMatching(request as CFDictionary, &item)
            if status == errSecItemNotFound { continue }
            guard status == errSecSuccess else { throw Failure(status: status) }
            guard let data = item as? Data, let value = String(data: data, encoding: .utf8) else {
                throw Failure(status: errSecDecode)
            }
            if source == legacyService {
                try save(value)
                SecItemDelete(query(service: legacyService) as CFDictionary)
            }
            return value
        }
        return nil
    }

    static func delete() throws {
        for source in [legacyService, service] {
            let status = SecItemDelete(query(service: source) as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else {
                throw Failure(status: status)
            }
        }
    }
}
