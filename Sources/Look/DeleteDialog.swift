import SwiftUI

/// Hộp hỏi trước khi xoá, thùng rác mở nắp nuốt tờ giấy rồi mới xoá.
/// Lucian UX/UI Prompt #436 · MIT License (c) 2026 Seokwoooo · https://lucianlabs.dev/uxui-prompt/#436
extension View {
    /// `item` khác nil thì hỏi. Bấm xoá: chạy hình thùng rác xong mới gọi `action`.
    func asksToDelete<Item>(_ item: Binding<Item?>, title: @escaping (Item) -> String, message: @escaping (Item) -> String,
                            confirm: String = "Xoá", cancel: String = "Huỷ", action: @escaping @MainActor (Item) -> Void) -> some View {
        modifier(Asking(item: item, title: title, message: message, confirm: confirm, cancel: cancel, action: action))
    }

    func asksToDelete(_ isAsking: Binding<Bool>, title: String, message: String, confirm: String = "Xoá", cancel: String = "Huỷ",
                      action: @escaping @MainActor () -> Void) -> some View {
        asksToDelete(Binding<Bool?>(get: { isAsking.wrappedValue ? true : nil }, set: { isAsking.wrappedValue = $0 != nil }),
                     title: { _ in title }, message: { _ in message }, confirm: confirm, cancel: cancel) { _ in action() }
    }
}

private struct Asking<Item>: ViewModifier {
    @Binding var item: Item?
    let title: (Item) -> String
    let message: (Item) -> String
    let confirm: String
    let cancel: String
    let action: @MainActor (Item) -> Void

    func body(content: Content) -> some View {
        content.background {
            // Gắn vào một lớp trống: màn đang có bảng khác mở ra từ chính nó thì vẫn hỏi được.
            Color.clear
                .fullScreenCover(isPresented: Binding(get: { item != nil }, set: { if !$0 { item = nil } })) {
                    if let item {
                        DeleteDialog(title: title(item), message: message(item), confirm: confirm, cancel: cancel) { agreed in
                            var plain = Transaction()
                            plain.disablesAnimations = true
                            withTransaction(plain) { self.item = nil }
                            if agreed { action(item) }
                        }
                        .presentationBackground(.clear)
                    }
                }
                .transaction { $0.disablesAnimations = true }
        }
    }
}

private struct DeleteDialog: View {
    let title: String
    let message: String
    let confirm: String
    let cancel: String
    let done: @MainActor (Bool) -> Void

    @State private var isIn = false
    @State private var isDeleting = false

    var body: some View {
        ZStack {
            Color.black.opacity(isIn ? 0.55 : 0).ignoresSafeArea()
                .onTapGesture { close(false) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                TrashCan(runs: isDeleting)
                    .padding(.bottom, 15)
                    .accessibilityHidden(true)
                Text(title).font(.headline).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if !message.isEmpty {
                    Text(message).font(.subheadline).foregroundStyle(Palette.textMuted).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                }
                HStack(spacing: 9) {
                    button(cancel, Palette.surfaceRaised) { close(false) }
                    button(confirm, Palette.danger) { delete() }
                }
                .padding(.top, 18)
                .disabled(isDeleting)
            }
            .foregroundStyle(Palette.text)
            .padding(20)
            .frame(width: 310)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Palette.text.opacity(0.18)))
            .shadow(color: .black.opacity(0.6), radius: 28, y: 18)
            .scaleEffect(isIn ? 1 : 0.9)
            .offset(y: isIn ? 0 : 14)
            .opacity(isIn ? 1 : 0)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape) { close(false) }
        }
        .onAppear { withAnimation(Motion.curve(0.3, 1.45, 0.5, 1, 0.55)) { isIn = true } }
    }

    private func button(_ text: String, _ plate: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(Palette.ink(on: plate))
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(plate, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressIn())
    }

    private func delete() {
        guard !isDeleting else { return }
        isDeleting = true
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        Task {
            try? await Task.sleep(for: .milliseconds(Motion.isReduced ? 50 : 1150))
            isDeleting = false
            close(true)
        }
    }

    private func close(_ agreed: Bool) {
        guard !isDeleting else { return }
        withAnimation(Motion.curve(0.5, 0, 0.75, 0, 0.26)) { isIn = false }
        Task {
            try? await Task.sleep(for: .milliseconds(Motion.isReduced ? 0 : 270))
            done(agreed)
        }
    }
}

/// Nút lún xuống khi bấm rồi bật lại.
struct PressIn: ButtonStyle {
    var scale: CGFloat = 0.95

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(configuration.isPressed ? .easeOut(duration: 0.12) : Motion.curve(0.34, 1.8, 0.5, 1, 0.45), value: configuration.isPressed)
    }
}

private struct TrashCan: View {
    let runs: Bool

    private struct Pose {
        var lid = 0.0
        var paper = -14.0
        var tilt = -8.0
        var shows = 0.0
        var wide = 1.0
        var tall = 1.0
    }

    private let line = StrokeStyle(lineWidth: 2.3, lineCap: .round, lineJoin: .round)
    /// Khung vẽ 32 x 32 phóng lên 39.
    private let unit: CGFloat = 39.0 / 32

    var body: some View {
        KeyframeAnimator(initialValue: Pose(), trigger: runs) { pose in
            ZStack {
                paper
                    .rotationEffect(.degrees(pose.tilt))
                    .offset(y: pose.paper * unit)
                    .opacity(pose.shows)
                    .mask(alignment: .top) { Rectangle().frame(width: 60, height: 50 + 10.5 * unit).offset(y: -50) }
                Self.lid.stroke(style: line)
                    .rotationEffect(.degrees(pose.lid), anchor: UnitPoint(x: 6.0 / 32, y: 9.5 / 32))
                Self.can.stroke(style: line)
                    .scaleEffect(x: pose.wide, y: pose.tall, anchor: UnitPoint(x: 0.5, y: 27.0 / 32))
            }
            .frame(width: 39, height: 39)
        } keyframes: { _ in
            KeyframeTrack(\.lid) {
                CubicKeyframe(runs ? -38 : 0, duration: 0.275)
                LinearKeyframe(runs ? -38 : 0, duration: 0.45)
                CubicKeyframe(runs ? 7 : 0, duration: 0.2)
                CubicKeyframe(0, duration: 0.15)
            }
            KeyframeTrack(\.paper) {
                LinearKeyframe(-14, duration: 0.175)
                CubicKeyframe(-12, duration: 0.15)
                CubicKeyframe(9, duration: 0.325)
                LinearKeyframe(14, duration: 0.1)
            }
            KeyframeTrack(\.tilt) {
                LinearKeyframe(-8, duration: 0.175)
                CubicKeyframe(-4, duration: 0.15)
                CubicKeyframe(0, duration: 0.325)
            }
            KeyframeTrack(\.shows) {
                LinearKeyframe(0, duration: 0.175)
                LinearKeyframe(runs ? 1 : 0, duration: 0.1)
                LinearKeyframe(runs ? 1 : 0, duration: 0.6)
                LinearKeyframe(0, duration: 0.05)
            }
            KeyframeTrack(\.wide) {
                LinearKeyframe(1, duration: 0.9)
                CubicKeyframe(runs ? 1.07 : 1, duration: 0.1)
                CubicKeyframe(1, duration: 0.2)
            }
            KeyframeTrack(\.tall) {
                LinearKeyframe(1, duration: 0.9)
                CubicKeyframe(runs ? 0.9 : 1, duration: 0.1)
                CubicKeyframe(1, duration: 0.2)
            }
        }
        .foregroundStyle(Palette.tabActive)
        .frame(width: 62, height: 62)
        .background(Palette.danger.opacity(0.22), in: RoundedRectangle(cornerRadius: 19, style: .continuous))
    }

    private var paper: some View {
        ZStack {
            Stroke24(points: [[CGPoint(x: 12.5, y: -1.5), CGPoint(x: 17.5, y: -1.5), CGPoint(x: 20.5, y: 1.5), CGPoint(x: 20.5, y: 9.5), CGPoint(x: 12.5, y: 9.5), CGPoint(x: 12.5, y: -1.5)]], side: 32)
                .fill(Palette.surface)
            Stroke24(points: [[CGPoint(x: 12.5, y: -1.5), CGPoint(x: 17.5, y: -1.5), CGPoint(x: 20.5, y: 1.5), CGPoint(x: 20.5, y: 9.5), CGPoint(x: 12.5, y: 9.5), CGPoint(x: 12.5, y: -1.5)],
                              [CGPoint(x: 14.5, y: 3.5), CGPoint(x: 18, y: 3.5)], [CGPoint(x: 14.5, y: 6), CGPoint(x: 18, y: 6)]], side: 32)
                .stroke(style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
        }
    }

    private static let lid = Stroke24(points: [[CGPoint(x: 5.5, y: 9.5), CGPoint(x: 26.5, y: 9.5)],
                                               [CGPoint(x: 12.5, y: 9), CGPoint(x: 12.5, y: 6.6), CGPoint(x: 13.6, y: 5.5), CGPoint(x: 18.4, y: 5.5), CGPoint(x: 19.5, y: 6.6), CGPoint(x: 19.5, y: 9)]], side: 32)
    private static let can = Stroke24(points: [[CGPoint(x: 8, y: 10.5), CGPoint(x: 9.3, y: 25.1), CGPoint(x: 10.1, y: 26.7), CGPoint(x: 11.7, y: 27.3), CGPoint(x: 20.3, y: 27.3), CGPoint(x: 21.9, y: 26.7), CGPoint(x: 22.7, y: 25.1), CGPoint(x: 24, y: 10.5)],
                                               [CGPoint(x: 13.5, y: 15), CGPoint(x: 13.5, y: 22.5)], [CGPoint(x: 18.5, y: 15), CGPoint(x: 18.5, y: 22.5)]], side: 32)
}
