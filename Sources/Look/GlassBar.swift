import SwiftUI

/// Thanh dưới kính mờ, nổi trên danh sách. Kính theo Lucian UX/UI Prompt #212, #474 · MIT License (c) 2026 Seokwoooo ·
/// https://lucianlabs.dev/uxui-prompt/#212
///
/// Thanh thật của iOS vẫn nằm bên dưới nhưng trong suốt (`GlassBar.clearSystemBar`): nó chừa chỗ cho danh sách, tự lui sau bàn phím
/// và là cái VoiceOver đọc. Lớp này lo phần nhìn và nhận chạm, vì cao hơn thanh thật một chút.
struct GlassBar: View {
    let titles: [(name: String, icon: String)]
    let picked: Int
    let pick: (Int) -> Void
    @Environment(\.verticalSizeClass) private var height

    var body: some View {
        let isLow = height == .compact
        GeometryReader { room in
            let step = (room.size.width - 12) / CGFloat(max(1, titles.count))
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: isLow ? 16 : 22, style: .continuous)
                    .fill(Palette.accent.opacity(0.24))
                    .frame(width: step)
                    .offset(x: CGFloat(picked) * step)
                    // Không nảy: ô ở hai đầu mà vượt quá thì lòi ra ngoài thanh.
                    .animation(Motion.ease(0.4), value: picked)
                HStack(spacing: 0) {
                    ForEach(titles.indices, id: \.self) { i in
                        let isOn = i == picked
                        let layout = isLow ? AnyLayout(HStackLayout(spacing: 7)) : AnyLayout(VStackLayout(spacing: 3))
                        layout {
                            Image(systemName: titles[i].icon)
                                .font(.system(size: isLow ? 17 : 20, weight: .medium))
                                .frame(height: 24)
                                .scaleEffect(isOn ? 1.08 : 1)
                                .animation(Motion.spring, value: isOn)
                            Text(titles[i].name).font(.system(size: 11.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(isOn ? Palette.tabActive : Palette.textMuted)
                        .frame(width: step)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture { pick(i) }
                    }
                }
            }
            .padding(6)
        }
        .frame(height: isLow ? 44 : 66)
        .background {
            let shape = RoundedRectangle(cornerRadius: isLow ? 22 : 28, style: .continuous)
            shape.fill(.ultraThinMaterial)
                .overlay(shape.fill(Palette.tabBar.opacity(0.5)))
                .overlay(shape.strokeBorder(Palette.text.opacity(0.14)))
                .shadow(color: Palette.shade(0.55), radius: 20, y: 12)
        }
        // Khe giữa hai nút không được để chạm lọt xuống danh sách bên dưới.
        .contentShape(Rectangle())
        .onTapGesture {}
        .padding(.horizontal, 10)
        .accessibilityHidden(true)
    }

    /// Gọi một lần lúc mở app, trước khi vẽ màn đầu.
    @MainActor
    static func clearSystemBar() {
        // Tên màn cũng màu kem như chữ trong app.
        let cream: [NSAttributedString.Key: Any] = [.foregroundColor: UIColor(Palette.text)]
        UINavigationBar.appearance().titleTextAttributes = cream
        UINavigationBar.appearance().largeTitleTextAttributes = cream
        // Có kính thật thì để nguyên thanh của iOS.
        if Liquid.isReal { return }
        let look = UITabBarAppearance()
        look.configureWithTransparentBackground()
        let clear: [NSAttributedString.Key: Any] = [.foregroundColor: UIColor.clear]
        for item in [look.stackedLayoutAppearance, look.inlineLayoutAppearance, look.compactInlineLayoutAppearance] {
            for state in [item.normal, item.selected, item.focused, item.disabled] {
                state.iconColor = .clear
                state.titleTextAttributes = clear
                state.badgeBackgroundColor = .clear
            }
        }
        UITabBar.appearance().standardAppearance = look
        UITabBar.appearance().scrollEdgeAppearance = look
        UITabBar.appearance().tintColor = .clear
        UITabBar.appearance().unselectedItemTintColor = .clear
    }
}
