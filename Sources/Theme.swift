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

/// Bảng màu theo icon rồng (kem, san hô, mực đen), nền tối. Sơn chốt 29/12: "màu tối". Xem HANDOFF mục 50.
enum Palette {
    static let background = Color(hex: 0x130D0C)
    static let surface = Color(hex: 0x201716)
    static let surfaceRaised = Color(hex: 0x2E211F)
    static let border = Color(hex: 0x483532)
    static let text = Color(hex: 0xFFF3DC)
    static let textMuted = Color(hex: 0xCDB9A8)
    static let accent = Color(hex: 0xEF7168)
    static let accentButton = Color(hex: 0xEF7168)
    /// Chữ và biểu tượng trên nền san hô phải là màu mực: chữ trắng chỉ đạt 2,9:1.
    static let onAccent = Color(hex: 0x1A0E0C)
    static let accent2 = Color(hex: 0xEBC994)
    static let tabBar = Color(hex: 0x181110)
    static let tabActive = Color(hex: 0xFF9086)
    static let thumb = Color(hex: 0x4A3430)
    static let fieldBorder = Color(hex: 0x8A6C64)
    static let danger = Color(hex: 0xC0293A)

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
