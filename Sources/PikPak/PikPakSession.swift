import Foundation

/// Phiên đăng nhập PikPak, cất nguyên khối trong Keychain. Mật khẩu (nếu ghi nhớ) cất riêng.
struct PikPakSession: Codable {
    var deviceId = PikPakSession.newDeviceId()
    var username = ""
    var userId = ""
    var accessToken = ""
    var refreshToken = ""
    var expiry = Date.distantPast
    var captchaToken = ""
    var captchaExpiry = Date.distantPast
    /// Cách gửi yêu cầu làm mới token đã chạy được lần trước (0, 1, 2).
    var refreshMode = 0

    var isLoggedIn: Bool { !refreshToken.isEmpty }

    private static let sessionKey = "pikpak.session"
    private static let passwordKey = "pikpak.password"

    static func load() -> PikPakSession {
        guard let data = Keychain.data(sessionKey),
              let saved = try? JSONDecoder().decode(PikPakSession.self, from: data) else { return PikPakSession() }
        return saved
    }

    func save() throws {
        try Keychain.set(try JSONEncoder().encode(self), for: Self.sessionKey)
    }

    static var savedPassword: String? {
        guard let p = Keychain.string(passwordKey), !p.isEmpty else { return nil }
        return p
    }

    static func savePassword(_ password: String?) throws {
        try Keychain.set(password, for: passwordKey)
    }

    /// 32 ký tự hex theo khuôn "xxxxxxxxxxxx4xxxyxxxxxxxxxxxxxxx" như web PikPak.
    static func newDeviceId() -> String {
        String("xxxxxxxxxxxx4xxxyxxxxxxxxxxxxxxx".map { c -> Character in
            let r = Int.random(in: 0..<16)
            switch c {
            case "x": return Character(String(r, radix: 16))
            case "y": return Character(String((r & 3) | 8, radix: 16))
            default: return c
            }
        })
    }
}
