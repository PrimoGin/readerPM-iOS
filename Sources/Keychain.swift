import Foundation
import Security

/// Kho bí mật của app (mật khẩu, token, khoá API). Chỉ mở được trên chính máy này, không theo bản sao lưu sang máy khác.
enum Keychain {
    private static let service = "com.sonhoang.readerpm.ios"

    struct Failure: LocalizedError {
        let status: OSStatus
        var errorDescription: String? { "Không lưu được vào Keychain (mã \(status))" }
    }

    private static func query(_ key: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: key,
        ]
    }

    static func data(_ key: String) -> Data? {
        var q = query(key)
        q[kSecReturnData] = true
        q[kSecMatchLimit] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }

    /// `nil` là xoá.
    static func set(_ data: Data?, for key: String) throws {
        guard let data else {
            let status = SecItemDelete(query(key) as CFDictionary)
            if status != errSecSuccess && status != errSecItemNotFound { throw Failure(status: status) }
            return
        }
        let change: [CFString: Any] = [kSecValueData: data]
        var status = SecItemUpdate(query(key) as CFDictionary, change as CFDictionary)
        if status == errSecItemNotFound {
            var add = query(key)
            add[kSecValueData] = data
            add[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status = SecItemAdd(add as CFDictionary, nil)
        }
        if status != errSecSuccess { throw Failure(status: status) }
    }

    static func string(_ key: String) -> String? {
        data(key).flatMap { String(data: $0, encoding: .utf8) }
    }

    static func set(_ text: String?, for key: String) throws {
        try set(text.map { Data($0.utf8) }, for: key)
    }
}
