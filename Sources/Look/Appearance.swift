import SwiftUI

/// Nền của app: tối, kem, hoặc theo iPhone. Trình phát và màn xem ảnh luôn tối.
enum Appearance: Int, CaseIterable {
    case dark, cream, system

    static let key = "look.scheme"
    static var picked: Appearance { Appearance(rawValue: UserDefaults.standard.integer(forKey: key)) ?? .dark }

    fileprivate var style: UIUserInterfaceStyle {
        switch self {
        case .dark: return .dark
        case .cream: return .light
        case .system: return .unspecified
        }
    }
}

extension View {
    /// Đặt nền cho cả cửa sổ, nên bảng và hộp thoại mở ra sau cũng theo. `preferredColorScheme` đổi về "theo máy" hay bị kẹt màu cũ.
    func wears(_ look: Appearance) -> some View { background(WindowDress(style: look.style).allowsHitTesting(false).accessibilityHidden(true)) }
}

private struct WindowDress: UIViewRepresentable {
    let style: UIUserInterfaceStyle

    final class Dress: UIView {
        var style = UIUserInterfaceStyle.dark { didSet { window?.overrideUserInterfaceStyle = style } }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            window?.overrideUserInterfaceStyle = style
        }
    }

    func makeUIView(context: Context) -> Dress {
        let view = Dress()
        view.style = style
        return view
    }

    func updateUIView(_ view: Dress, context: Context) { if view.style != style { view.style = style } }
}
