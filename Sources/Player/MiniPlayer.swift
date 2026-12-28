import SwiftUI

/// Phim thu nhỏ, nổi trên mọi tab của app. Kéo đi đâu cũng được, thả ra thì về góc gần nhất.
struct MiniPlayer: View {
    let model: PlayerModel
    @Environment(Playback.self) private var playback
    @State private var corner = UnitPoint.bottomTrailing
    @State private var drag = CGSize.zero
    @State private var showsButtons = true

    var body: some View {
        GeometryReader { space in
            let width = min(230, space.size.width * 0.56), size = CGSize(width: width, height: width * 9 / 16)
            ZStack {
                MiniSurface(model: model)
                if model.isLoading { ProgressView().tint(.white) }
                if let error = model.error { Text(error).font(.caption2).padding(8).multilineTextAlignment(.center) }
                if showsButtons || !model.isPlaying { buttons.background(.black.opacity(0.35)) }
            }
            .foregroundStyle(.white)
            .frame(width: size.width, height: size.height)
            .background(.black)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.border))
            .shadow(color: .black.opacity(0.5), radius: 10, y: 4)
            .contentShape(Rectangle())
            .onTapGesture { showsButtons.toggle() }
            .position(place(size, in: space.size))
            .offset(drag)
            .gesture(DragGesture().onChanged { drag = $0.translation }.onEnded { move in
                let at = place(size, in: space.size)
                withAnimation(.spring(duration: 0.35)) {
                    corner = UnitPoint(x: at.x + move.predictedEndTranslation.width < space.size.width / 2 ? 0 : 1,
                                       y: at.y + move.predictedEndTranslation.height < space.size.height / 2 ? 0 : 1)
                    drag = .zero
                }
            })
        }
        .task(id: showsButtons) {
            guard showsButtons else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { showsButtons = false }
        }
    }

    /// Chừa thanh tiêu đề ở trên và thanh tab ở dưới.
    private func place(_ size: CGSize, in room: CGSize) -> CGPoint {
        CGPoint(x: corner.x == 0 ? size.width / 2 + 12 : room.width - size.width / 2 - 12,
                y: corner.y == 0 ? size.height / 2 + 64 : room.height - size.height / 2 - 66)
    }

    private var buttons: some View {
        HStack(spacing: 6) {
            button("xmark", "Đóng phim") { model.close() }
            button(model.isPlaying ? "pause.fill" : "play.fill", model.isPlaying ? "Tạm dừng" : "Phát") { model.togglePlay() }
            button("arrow.up.left.and.arrow.down.right", "Xem toàn màn hình") { playback.expand() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func button(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 19, weight: .semibold)).frame(width: 52, height: 52).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
