import Foundation
import Security

enum LocalStore {
    private static let service = "com.kanwat.scannerstudio.iphone.pairing"
    private static var keyQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service, kSecAttrAccount as String: "last-pc"]
    }

    static func loadPair() throws -> PairingInfo? {
        var query = keyQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw StoreError.keychain(status) }
        let pair = try JSONDecoder().decode(PairingInfo.self, from: data)
        // Revalidate persisted data before using the URL constructor.
        guard PairingInfo.manual(host: pair.host, port: String(pair.port), code: pair.code) != nil else {
            throw StoreError.invalidPair
        }
        return pair
    }

    static func savePair(_ pair: PairingInfo) throws {
        let data = try JSONEncoder().encode(pair)
        let attributes: [String: Any] = [kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        var status = SecItemUpdate(keyQuery as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var query = keyQuery
            attributes.forEach { query[$0.key] = $0.value }
            status = SecItemAdd(query as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw StoreError.keychain(status) }
    }

    static func forgetPair() throws {
        let status = SecItemDelete(keyQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw StoreError.keychain(status) }
    }

    private static func historyURL() throws -> URL {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        var directory = base.appendingPathComponent("ScannerStudio", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.complete])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        return directory.appendingPathComponent("scan-history.json")
    }

    static func loadHistory() throws -> [ScanRecord] {
        let url = try historyURL()
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try JSONDecoder().decode([ScanRecord].self, from: Data(contentsOf: url))
    }

    static func saveHistory(_ records: [ScanRecord]) throws {
        try JSONEncoder().encode(records).write(to: historyURL(), options: [.atomic, .completeFileProtection])
    }

    enum StoreError: LocalizedError {
        case keychain(OSStatus), invalidPair
        var errorDescription: String? {
            switch self {
            case .keychain: return "Could not access the saved PC. Unlock the iPhone and try again."
            case .invalidPair: return "The saved PC is invalid. Scan its pairing QR again."
            }
        }
    }
}
