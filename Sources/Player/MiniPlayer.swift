import SwiftUI

/// Phim thu nhỏ, nổi trên mọi tab của app. Ném về góc nào thì bay về góc đó; ném sát mép thì giấu gần hết, chừa cái tai để kéo ra.
/// Lucian UX/UI Prompt #347 · MIT License (c) 2026 Seokwoooo · https://lucianlabs.dev/uxui-prompt/#347
struct MiniPlayer: View {
    let model: PlayerModel
    @Environment(Playback.self) private var playback
    @State private var corner = UnitPoint.bottomTrailing
    @State private var isTucked = false
    @State private var drag = CGSize.zero
    @State private var isHeld = false
    @State private var showsButtons = true

    /// Phần còn thò ra khi giấu vào mép.
    private let ear: CGFloat = 28

    var body: some View {
        GeometryReader { space in
            let width = min(230, space.size.width * 0.56), size = CGSize(width: width, height: width * 9 / 16)
            ZStack {
                MiniSurface(model: model)
                if model.isLoading { ProgressView().tint(.white) }
                if let error = model.error { Text(error).font(.caption2).padding(8).multilineTextAlignment(.center) }
                if !isTucked && (showsButtons || !model.isPlaying) { buttons.background(.black.opacity(0.4)) }
            }
            .foregroundStyle(.white)
            .frame(width: size.width, height: size.height)
            .background(.black)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.text.opacity(0.18)))
            .overlay(alignment: corner.x == 0 ? .trailing : .leading) { if isTucked && !isHeld { handle.transition(.opacity) } }
            .shadow(color: .black.opacity(0.55), radius: 14, y: 8)
            .contentShape(Rectangle())
            .onTapGesture {
                if isTucked { settle { isTucked = false } } else { showsButtons.toggle() }
            }
            .position(place(size, in: space.size))
            .offset(drag)
            .gesture(DragGesture().onChanged {
                isHeld = true
                drag = $0.translation
            }.onEnded { move in
                let from = place(size, in: space.size), speed = move.velocity
                let x = from.x + move.translation.width + speed.width * 0.18, y = from.y + move.translation.height + speed.height * 0.18
                settle {
                    corner = UnitPoint(x: x < space.size.width / 2 ? 0 : 1, y: y < space.size.height / 2 ? 0 : 1)
                    isTucked = x < 24 || x > space.size.width - 24
                    drag = .zero
                    isHeld = false
                }
            })
        }
        .onAppear { showsButtons = true }
        .task(id: showsButtons) {
            guard showsButtons else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { showsButtons = false }
        }
    }

    private func settle(_ change: () -> Void) {
        withAnimation(Motion.isReduced ? nil : .interpolatingSpring(stiffness: 240, damping: 25), change)
    }

    /// Chừa thanh tiêu đề ở trên và thanh kính ở dưới.
    private func place(_ size: CGSize, in room: CGSize) -> CGPoint {
        let side = isTucked ? ear - size.width / 2 : size.width / 2 + 12
        return CGPoint(x: corner.x == 0 ? side : room.width - side,
                       y: corner.y == 0 ? size.height / 2 + 64 : room.height - size.height / 2 - 66)
    }

    private var handle: some View {
        Image(systemName: corner.x == 0 ? "chevron.right" : "chevron.left")
            .font(.system(size: 15, weight: .heavy))
            .foregroundStyle(Palette.onAccent)
            .frame(width: ear, height: 60)
            .background(Palette.text, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityLabel("Kéo phim ra lại")
            .accessibilityAddTraits(.isButton)
    }

    private var buttons: some View {
        HStack(spacing: 6) {
            button("Đóng phim") { model.close() } icon: { Image(systemName: "xmark") }
            button(model.isPlaying ? "Tạm dừng" : "Phát") { model.togglePlay() } icon: { PlayPauseIcon(isPlaying: model.isPlaying, size: 18) }
            button("Xem toàn màn hình") { playback.expand() } icon: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func button(_ label: String, action: @escaping () -> Void, @ViewBuilder icon: () -> some View) -> some View {
        Button(action: action) {
            icon().font(.system(size: 19, weight: .semibold)).frame(width: 52, height: 52).contentShape(Rectangle())
        }
        .buttonStyle(PressIn(scale: 0.88))
        .accessibilityLabel(label)
    }
}

/// Mượn khung hình của trình phát; mở lại toàn màn hình thì trình phát lấy về.
private struct MiniSurface: UIViewRepresentable {
    let model: PlayerModel

    func makeUIView(context: Context) -> UIView {
        let box = UIView()
        box.backgroundColor = .black
        box.isUserInteractionEnabled = false
        model.surface.frame = box.bounds
        model.surface.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        box.addSubview(model.surface)
        return box
    }

    func updateUIView(_ box: UIView, context: Context) {}
}
