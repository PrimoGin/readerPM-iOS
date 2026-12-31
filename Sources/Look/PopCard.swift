import SwiftUI

/// Thẻ nhỏ bung ra từ đúng nút vừa bấm, như menu của readerPM trên Android. Nút ở nửa trên thì thẻ mở xuống, nửa dưới thì mở lên.
struct PopCard<Content: View>: View {
    /// Chỗ của nút và cỡ màn hình, cùng một hệ toạ độ.
    let button: CGRect
    let room: CGSize
    var width: CGFloat = 290
    var most: CGFloat = 400
    @ViewBuilder let content: () -> Content

    @State private var tall: CGFloat = 0
    @State private var isOpen = false

    var body: some View {
        let opensDown = button.midY < room.height / 2
        let space = (opensDown ? room.height - button.maxY : button.minY) - 14
        let width = min(self.width, room.width - 16)
        let height = max(44, min(tall, most, space))
        let left = min(max(8, button.midX - width / 2), room.width - 8 - width)
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        let from = UnitPoint(x: (button.midX - left) / width, y: opensDown ? 0 : 1)
        // Còn dòng khuất phía dưới thì mép thẻ mờ dần, để biết là cuộn được.
        let hides = tall > height + 1
        ScrollView {
            content()
                .padding(.bottom, hides ? 14 : 0)
                .frame(width: width)
                .background { GeometryReader { inside in Color.clear.onChange(of: inside.size.height, initial: true) { measured(inside.size.height) } } }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: width, height: height)
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .black.opacity(hides ? 0.12 : 1)], startPoint: .top, endPoint: .bottom).frame(height: 34)
            }
        }
        .clipShape(shape)
        .liquid(shape, tint: Palette.surface.opacity(0.45))
        .contentShape(shape)
        .scaleEffect(isOpen ? 1 : 0.6, anchor: from)
        .opacity(isOpen ? 1 : 0)
        .offset(x: left, y: opensDown ? button.maxY + 6 : button.minY - 6 - height)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .transition(.asymmetric(insertion: .identity, removal: .opacity))
        .accessibilityAddTraits(.isModal)
    }

    private func measured(_ new: CGFloat) {
        guard new > 0, abs(new - tall) > 0.5 else { return }
        if isOpen {
            withAnimation(Motion.ease(0.25)) { tall = new } // sang trang khác trong thẻ
        } else {
            tall = new
            withAnimation(Motion.spring(0.38)) { isOpen = true }
        }
    }
}

/// Một dòng trong thẻ: biểu tượng, chữ, và dấu tích, giá trị hoặc mũi tên ở cuối.
struct PopRow: View {
    let icon: String
    let title: String
    var note = ""
    var value = ""
    var isOn = false
    var opens = false
    var downloads = false
    let action: () -> Void

    var body: some View {
        Button {
            Motion.tick()
            action()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 17, weight: .medium)).foregroundStyle(Palette.tabActive).frame(width: 24).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).lineLimit(2)
                    if !note.isEmpty { Text(note).font(.footnote).foregroundStyle(Palette.textMuted).lineLimit(3) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0).layoutPriority(-2) // nhường chỗ cho giá trị trước
                if !value.isEmpty { Text(value).font(.footnote).foregroundStyle(Palette.textMuted).lineLimit(1).truncationMode(.middle).layoutPriority(-1) }
                if isOn { Image(systemName: "checkmark").font(.subheadline.weight(.bold)).foregroundStyle(Palette.tabActive) }
                if downloads { Image(systemName: "arrow.down.circle").foregroundStyle(Palette.tabActive) }
                if opens { Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.textMuted) }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(PopPress())
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private struct PopPress: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.background(Palette.text.opacity(configuration.isPressed ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }
}

struct PopLine: View {
    var body: some View { Rectangle().fill(Palette.text.opacity(0.14)).frame(height: 1).padding(.horizontal, 12).padding(.vertical, 4).accessibilityHidden(true) }
}
