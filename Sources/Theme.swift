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

private extension Color {
    /// Màu tự đổi theo nền tối hay nền kem của chỗ đang vẽ.
    init(night: UInt32, day: UInt32) {
        let dark = UIColor(Color(hex: night)), light = UIColor(Color(hex: day))
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .light ? light : dark })
    }
}

/// Bảng màu theo icon rồng (kem, san hô, mực đen). Mỗi màu có bản nền tối và bản nền kem, xem HANDOFF mục 50. Trình phát luôn dùng bản tối.
enum Palette {
    static let background = Color(night: 0x130D0C, day: 0xFFF3DC)
    static let surface = Color(night: 0x201716, day: 0xFFFCF5)
    static let surfaceRaised = Color(night: 0x2E211F, day: 0xFBE0CC)
    static let border = Color(night: 0x483532, day: 0xE8D5BA)
    static let text = Color(night: 0xFFF3DC, day: 0x1A0E0C)
    static let textMuted = Color(night: 0xCDB9A8, day: 0x6A5247)
    static let accent = Color(hex: 0xEF7168)
    static let accentButton = Color(hex: 0xEF7168)
    /// Chữ và biểu tượng trên nền san hô phải là màu mực: chữ trắng chỉ đạt 2,9:1.
    static let onAccent = Color(hex: 0x1A0E0C)
    static let accent2 = Color(night: 0xEBC994, day: 0x8C5A17)
    static let tabBar = Color(night: 0x181110, day: 0xFFF9EC)
    static let tabActive = Color(night: 0xFF9086, day: 0xAD3634)
    static let thumb = Color(night: 0x4A3430, day: 0xEBC4AE)
    static let fieldBorder = Color(night: 0x8A6C64, day: 0x9A7F6E)
    static let danger = Color(night: 0xC0293A, day: 0xB3202C)

    /// Bóng đổ: nền kem thì nhạt đi và ngả nâu, đen đặc nhìn như vết bẩn.
    static func shade(_ dark: Double) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .light ? UIColor(red: 0.35, green: 0.2, blue: 0.12, alpha: dark * 0.42) : UIColor(white: 0, alpha: dark) })
    }

    /// Màu chữ hợp với màu nút.
    static func ink(on plate: Color) -> Color { plate == accentButton ? onAccent : plate == danger ? .white : text }
}

extension View {
    /// Nút chính: nền san hô, chữ màu mực. Đặt ngay trên nội dung nên thắng mọi `foregroundStyle` ở ngoài.
    func accentPlate(in shape: some Shape) -> some View { modifier(AccentPlate(shape: shape)) }
}

private struct AccentPlate<Plate: Shape>: ViewModifier {
    let shape: Plate
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        // Nút chưa bấm được: nền nâu, chữ kem nhạt; để nguyên san hô rồi làm mờ thì chữ màu mực không đọc nổi.
        let ink = isEnabled ? Palette.onAccent : Palette.textMuted
        content.foregroundStyle(ink).tint(ink).background(isEnabled ? Palette.accentButton : Palette.thumb, in: shape)
    }
}
