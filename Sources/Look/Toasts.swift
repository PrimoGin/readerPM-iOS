import Observation
import SwiftUI

/// Thẻ báo ngắn ở cuối màn hình, có thể kèm Hoàn tác. Nằm trên mọi tab, dưới các bảng mở ra.
@MainActor
@Observable
final class Toasts {
    static let shared = Toasts()

    struct One: Identifiable {
        let id = UUID()
        let text: String
        let undone: String
        let undo: (@MainActor () -> Void)?
        /// Chạy khi thẻ biến mất mà không hoàn tác.
        let keep: (@MainActor () -> Void)?
        var isUndone = false
        /// Hướng bay ra khi vuốt bỏ.
        var leaves: CGFloat = 0
    }

    private(set) var list: [One] = []

    func show(_ text: String, undone: String = "Đã hoàn tác", keep: (@MainActor () -> Void)? = nil, undo: (@MainActor () -> Void)? = nil) {
        withAnimation(Motion.curve(0.3, 1.42, 0.52, 1, 0.62)) { list.append(One(text: text, undone: undone, undo: undo, keep: keep)) }
        if list.count > 3 { remove(list[0].id) }
        UIAccessibility.post(notification: .announcement, argument: text)
    }

    func undo(_ id: UUID) {
        guard let i = list.firstIndex(where: { $0.id == id }), !list[i].isUndone, let undo = list[i].undo else { return }
        undo()
        withAnimation(Motion.ease(0.35)) { list[i].isUndone = true }
    }

    func remove(_ id: UUID, to side: CGFloat = 0) {
        guard let i = list.firstIndex(where: { $0.id == id }) else { return }
        list[i].leaves = side
        let one = list[i]
        withAnimation(Motion.curve(0.4, 0, 0.6, 1, 0.26)) { list.removeAll { $0.id == id } }
        if !one.isUndone { one.keep?() }
    }
}

/// Lucian UX/UI Prompt #435 · MIT License (c) 2026 Seokwoooo · https://lucianlabs.dev/uxui-prompt/#435
struct ToastStack: View {
    private var toasts: Toasts { .shared }

    var body: some View {
        ZStack(alignment: .bottom) {
            ForEach(Array(toasts.list.enumerated()), id: \.element.id) { i, one in
                let depth = CGFloat(toasts.list.count - 1 - i)
                ToastCard(one: one, isBack: depth > 0)
                    .scaleEffect(1 - depth * 0.055, anchor: .bottom)
                    .offset(y: -depth * 11)
                    .transition(.asymmetric(insertion: .offset(y: 84).combined(with: .scale(scale: 0.9)).combined(with: .opacity),
                                            removal: .offset(y: 14).combined(with: .scale(scale: 0.94)).combined(with: .opacity)))
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: 480)
    }
}

private struct ToastCard: View {
    let one: Toasts.One
    let isBack: Bool
    @State private var drag: CGFloat = 0
    @State private var shows = false
    @State private var left: CGFloat = 1

    var body: some View {
        HStack(spacing: 11) {
            ZStack {
                Circle().fill(Palette.accent2)
                    .overlay {
                        Stroke24.tick.trim(from: 0, to: shows ? 1 : 0)
                            .stroke(Palette.onAccent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                            .padding(4)
                            .animation(Motion.ease(0.4)?.delay(0.22), value: shows)
                    }
                    .scaleEffect(one.isUndone ? 0.4 : shows ? 1 : 0.3)
                    .rotationEffect(.degrees(one.isUndone ? 90 : 0))
                    .opacity(one.isUndone ? 0 : 1)
                Circle().fill(Palette.thumb)
                    .overlay { Image(systemName: "arrow.uturn.backward").font(.system(size: 12, weight: .bold)) }
                    .scaleEffect(one.isUndone ? 1 : 0.4)
                    .rotationEffect(.degrees(one.isUndone ? 0 : -90))
                    .opacity(one.isUndone ? 1 : 0)
            }
            .frame(width: 24, height: 24)
            .animation(Motion.curve(0.34, 1.6, 0.5, 1, 0.45), value: one.isUndone)
            .animation(Motion.curve(0.34, 1.7, 0.5, 1, 0.5)?.delay(0.08), value: shows)
            .accessibilityHidden(true)
            Text(one.isUndone ? one.undone : one.text)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .truncationMode(.middle)
                .contentTransition(.opacity)
                .frame(maxWidth: .infinity, alignment: .leading)
            if one.undo != nil && !one.isUndone {
                Button("Hoàn tác") { Toasts.shared.undo(one.id) }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Palette.tabActive)
                    .frame(minHeight: 44)
                    .padding(.horizontal, 12)
                    .contentShape(Rectangle())
                    .buttonStyle(.plain)
            }
        }
        .opacity(isBack ? 0 : 1)
        .foregroundStyle(Palette.text)
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .frame(minHeight: 58)
        .background(Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.text.opacity(0.18)))
        .overlay(alignment: .bottom) {
            Capsule().fill(Palette.accent2.opacity(0.75)).frame(height: 2).scaleEffect(x: left, anchor: .leading).padding(.horizontal, 18)
                .opacity(isBack || Motion.isReduced ? 0 : 1)
                .accessibilityHidden(true)
        }
        .shadow(color: .black.opacity(0.5), radius: 14, y: 8)
        .offset(x: drag)
        .rotationEffect(.degrees(Double(drag) / 60))
        .gesture(DragGesture(minimumDistance: 10).onChanged { drag = $0.translation.width }.onEnded { move in
            let speed = move.velocity.width
            guard abs(move.translation.width) > 80 || abs(speed) > 600 else { return withAnimation(Motion.curve(0.3, 1.42, 0.52, 1, 0.62)) { drag = 0 } }
            let side: CGFloat = (abs(speed) > 600 ? speed : move.translation.width) > 0 ? 1 : -1
            withAnimation(Motion.curve(0.4, 0, 0.6, 1, 0.26)) { drag = side * 480 }
            Task {
                try? await Task.sleep(for: .milliseconds(200))
                Toasts.shared.remove(one.id, to: side)
            }
        })
        .task(id: one.isUndone) {
            shows = true
            var time = one.isUndone ? 1.6 : 4.5
            left = 1
            #if DEBUG
            // Bài bấm thử chờ mọi hình động dừng hẳn mới tìm nút, nên lúc đó thẻ đứng lâu và không chạy vạch.
            if UserDefaults.standard.bool(forKey: "the-dung") { time = 40 } else { withAnimation(.linear(duration: time)) { left = 0 } }
            #else
            withAnimation(.linear(duration: time)) { left = 0 }
            #endif
            try? await Task.sleep(for: .seconds(time))
            if !Task.isCancelled { Toasts.shared.remove(one.id) }
        }
    }
}
