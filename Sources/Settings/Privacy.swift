import Observation
import SwiftUI

/// Chế độ kín đáo: làm mờ tên phim và ảnh bìa, che màn hình khi chuyển app.
@MainActor
@Observable
final class Privacy {
    static let shared = Privacy()

    var isOn = UserDefaults.standard.bool(forKey: "privacy.on") {
        didSet { UserDefaults.standard.set(isOn, forKey: "privacy.on") }
    }

    /// Không hiện thẻ "Tiếp tục xem" ở Thư viện; chỗ đang xem dở vẫn được nhớ.
    var hidesRecent = UserDefaults.standard.bool(forKey: "privacy.recent") {
        didSet { UserDefaults.standard.set(hidesRecent, forKey: "privacy.recent") }
    }

    private init() {}
}

extension View {
    /// Tên phim, ảnh bìa: mờ đi khi bật chế độ kín đáo.
    func secret(_ radius: CGFloat = 7) -> some View { modifier(Secret(radius: radius)) }
}

private struct Secret: ViewModifier {
    let radius: CGFloat

    func body(content: Content) -> some View {
        let on = Privacy.shared.isOn
        content
            .blur(radius: on ? radius : 0)
            .accessibilityHidden(on)
    }
}

/// Con mắt trên thanh tiêu đề.
struct PrivacyButton: View {
    var body: some View {
        let on = Privacy.shared.isOn
        Button(on ? "Tắt chế độ kín đáo" : "Bật chế độ kín đáo", systemImage: on ? "eye.slash" : "eye") {
            withAnimation(.easeOut(duration: 0.2)) { Privacy.shared.isOn.toggle() }
        }
    }
}

/// Tấm che khi rời app, để màn hình chuyển app không lộ gì.
struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()
            Image(systemName: "eye.slash").font(.system(size: 44)).foregroundStyle(Palette.textMuted)
        }
    }
}
