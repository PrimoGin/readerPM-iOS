import SwiftUI

/// Kính thật của iOS 26 trở lên (Liquid Glass). Cần dựng bằng Xcode 26; dựng bằng bản cũ hoặc máy iOS 17, 18 thì dùng kính mờ tự vẽ.
enum Liquid {
    static var isReal: Bool {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { return true }
        #endif
        return false
    }
}

extension View {
    @ViewBuilder func liquid<S: InsettableShape>(_ shape: S, touch: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            glassEffect(touch ? .regular.interactive() : .regular, in: shape)
        } else { frosted(shape) }
        #else
        frosted(shape)
        #endif
    }

    private func frosted<S: InsettableShape>(_ shape: S) -> some View {
        background {
            shape.fill(.ultraThinMaterial)
                .overlay(shape.fill(Palette.tabBar.opacity(0.5)))
                .overlay(shape.strokeBorder(Palette.text.opacity(0.14)))
        }
    }
}

#if DEBUG
/// Màn xem trước cho Sơn duyệt: thẻ phụ đề và nút trình phát bằng kính thật. Chưa nối vào trình phát.
struct GlassSample: View {
    @State private var isOpen = false
    @State private var shift: CGFloat = 0

    var body: some View {
        ZStack(alignment: .topTrailing) {
            scene.ignoresSafeArea()
            Text("Hôm nay trời đẹp quá nhỉ").font(.system(size: 19, weight: .semibold)).foregroundStyle(.white).shadow(color: .black, radius: 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).padding(.bottom, 190)
            VStack(alignment: .trailing, spacing: 10) {
                HStack(spacing: 10) {
                    round("chevron.left") {}
                    Spacer()
                    round("captions.bubble") { withAnimation(.spring(duration: 0.45, bounce: 0.3)) { isOpen.toggle() } }
                    round("speaker.wave.2") {}
                    round("ellipsis") {}
                }
                if isOpen { card.transition(.scale(scale: 0.2, anchor: .init(x: 0.62, y: 0)).combined(with: .opacity)) }
            }
            .padding(.horizontal, 16)
            HStack(spacing: 40) {
                round("gobackward.10") {}
                Image(systemName: "pause.fill").font(.system(size: 30)).frame(width: 78, height: 78).liquid(Circle(), touch: true)
                round("goforward.10") {}
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).padding(.bottom, 60)
        }
        .foregroundStyle(.white)
        .task { withAnimation(.linear(duration: 9).repeatForever(autoreverses: true)) { shift = 1 } }
    }

    private func round(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).font(.system(size: 19, weight: .medium)).frame(width: 48, height: 48).contentShape(Circle()) }
            .buttonStyle(.plain).liquid(Circle(), touch: true).accessibilityLabel(icon)
    }

    private var card: some View {
        VStack(spacing: 0) {
            ForEach([("nosign", "Tắt phụ đề", ""), ("cloud", "PikPak nghe và dịch", "checkmark"), ("iphone", "Máy nghe rồi dịch", ""),
                     ("doc.text", "File phụ đề", "chevron.right"), ("textformat.size", "Chỉnh chữ", "chevron.right"), ("ellipsis", "Thêm", "chevron.right")], id: \.1) { row in
                HStack(spacing: 12) {
                    Image(systemName: row.0).foregroundStyle(Palette.tabActive).frame(width: 24)
                    Text(row.1)
                    Spacer()
                    Image(systemName: row.2.isEmpty ? "circle" : row.2).font(.footnote.weight(.semibold)).opacity(row.2.isEmpty ? 0 : 0.9)
                }
                .padding(.horizontal, 14).frame(height: 46)
            }
        }
        .padding(6).frame(width: 290)
        .liquid(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    /// Cảnh giả có nhiều mảng màu trôi chậm, để thấy kính bẻ cong hình phía sau.
    private var scene: some View {
        GeometryReader { room in
            ZStack {
                LinearGradient(colors: [Color(hex: 0x2B4C7E), Color(hex: 0xF0A36B), Color(hex: 0x1E2D3D)], startPoint: .top, endPoint: .bottom)
                ForEach(0..<9, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 6)
                        .fill([Color(hex: 0xF5D28A), Color(hex: 0x3D7A78), Color(hex: 0xB4473F)][i % 3])
                        .frame(width: 34, height: 130 + CGFloat(i * 37 % 160))
                        .position(x: CGFloat(i) * 52 + shift * 60 - 20, y: 210 + CGFloat(i * 71 % 260))
                }
            }
            .frame(width: room.size.width, height: room.size.height)
        }
    }
}
#endif
