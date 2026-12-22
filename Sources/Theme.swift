import SwiftUI

extension Color {
    /// Màu từ mã hex RGB, ví dụ `Color(hex: 0x15122B)`.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// Bảng màu lấy từ minh hoạ đã duyệt (research/mockup).
enum Palette {
    static let background = Color(hex: 0x15122B)
    static let surface = Color(hex: 0x211D40)
    static let surfaceRaised = Color(hex: 0x2E2955)
    static let border = Color(hex: 0x3D3769)
    static let text = Color(hex: 0xFFF4FA)
    static let textMuted = Color(hex: 0xC9BCD9)
    static let accent = Color(hex: 0xE6468E)
    static let accentButton = Color(hex: 0xC42E73)
    static let accent2 = Color(hex: 0xB98AE0)
    static let tabBar = Color(hex: 0x1B1735)
    static let tabActive = Color(hex: 0xFF7DB4)
    static let thumb = Color(hex: 0x4A4280)
    static let fieldBorder = Color(hex: 0x6A60A0)
}
