import SwiftUI

// MARK: - Nút phát biến hình

/// Lucian UX/UI Prompt #474 · MIT License (c) 2026 Seokwoooo · https://lucianlabs.dev/uxui-prompt/#474
/// Tam giác phát tách đôi thành hai vạch tạm dừng.
struct PlayPauseIcon: View {
    let isPlaying: Bool
    var size: CGFloat = 26

    var body: some View {
        Bars(share: isPlaying ? 1 : 0)
            .frame(width: size, height: size * 1.12)
            .offset(x: isPlaying ? 0 : size * 0.08)
            .animation(Motion.curve(0.5, 0, 0.2, 1.2, 0.38), value: isPlaying)
    }

    private struct Bars: Shape {
        var share: CGFloat
        var animatableData: CGFloat {
            get { share }
            set { share = newValue }
        }

        func path(in rect: CGRect) -> Path {
            let play: [[(CGFloat, CGFloat)]] = [[(0, 0), (0.5, 0.25), (0.5, 0.75), (0, 1)], [(0.5, 0.25), (1, 0.5), (1, 0.5), (0.5, 0.75)]]
            let pause: [[(CGFloat, CGFloat)]] = [[(0.04, 0), (0.36, 0), (0.36, 1), (0.04, 1)], [(0.64, 0), (0.96, 0), (0.96, 1), (0.64, 1)]]
            var path = Path()
            for (a, b) in zip(play, pause) {
                let points = zip(a, b).map { from, to in
                    CGPoint(x: rect.minX + rect.width * (from.0 + (to.0 - from.0) * share), y: rect.minY + rect.height * (from.1 + (to.1 - from.1) * share))
                }
                path.addLines(points)
                path.closeSubpath()
            }
            return path
        }
    }
}

// MARK: - Thanh tua

/// Lucian UX/UI Prompt #017 · MIT License (c) 2026 Seokwoooo · https://lucianlabs.dev/uxui-prompt/#017
/// Kéo thì nút to ra, bong bóng ghi giờ nghiêng theo tay.
struct SeekBar: View {
    /// 0 tới 1.
    let value: Double
    /// Các vạch chương, 0 tới 1.
    var marks: [Double] = []
    /// Đoạn đang lặp, 0 tới 1.
    var loop: ClosedRange<Double>?
    let label: (Double) -> String
    /// Gọi liên tục lúc kéo.
    let move: (Double) -> Void
    let end: (Double) -> Void
    /// Nhích bằng VoiceOver: -1 hoặc 1.
    let nudge: (Int64) -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var held: Double?
    /// Máy ngắt cử chỉ giữa chừng (kéo thông báo xuống chẳng hạn) thì `onEnded` không chạy.
    @GestureState private var touches = false
    @State private var tilt = 0.0
    @State private var last = (x: CGFloat(0), at: Date())
    @State private var rest: Task<Void, Never>?

    var body: some View {
        let isHeld = held != nil
        GeometryReader { room in
            let width = room.size.width, at = CGFloat(min(1, max(0, held ?? value))) * width, middle = room.size.height / 2
            ZStack(alignment: .topLeading) {
                Capsule().fill(Palette.thumb).frame(width: width, height: 8).position(x: width / 2, y: middle)
                Capsule().fill(Palette.accent).frame(width: max(8, at), height: 8).position(x: max(8, at) / 2, y: middle)
                if let loop {
                    let from = width * CGFloat(min(1, max(0, loop.lowerBound))), to = width * CGFloat(min(1, max(0, loop.upperBound)))
                    Capsule().strokeBorder(Palette.accent2, lineWidth: 2).frame(width: max(6, to - from), height: 16).position(x: (from + max(from + 6, to)) / 2, y: middle)
                }
                ForEach(marks, id: \.self) { mark in
                    Capsule().fill(Palette.text.opacity(0.85)).frame(width: 2, height: 14).position(x: width * CGFloat(min(1, max(0, mark))), y: middle)
                }
                Circle()
                    .fill(Palette.text)
                    .frame(width: 24, height: 24)
                    .background { Circle().fill(Palette.accent.opacity(0.28)).padding(isHeld ? -9 : 0) }
                    .scaleEffect(isHeld ? 1.2 : 1)
                    .animation(Motion.spring(0.35), value: isHeld)
                    .position(x: at, y: middle)
                bubble(held ?? value)
                    .rotationEffect(.degrees(tilt), anchor: .bottom)
                    .scaleEffect(isHeld ? 1.05 : 0.01, anchor: .bottom)
                    .opacity(isHeld ? 1 : 0)
                    .animation(Motion.spring(0.45), value: isHeld)
                    // Bong bóng không tràn ra ngoài mép màn hình.
                    .position(x: min(max(at, 26), width - 26), y: middle - 42)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).updating($touches) { _, on, _ in on = true }.onChanged { drag($0.location.x, width) }.onEnded { drop($0.location.x, width) })
        }
        .frame(height: 44)
        .onChange(of: touches) {
            guard !touches, let left = held else { return }
            Task {
                // `onEnded` chạy cùng nhịp; còn sót lại thì mới tự thả.
                try? await Task.sleep(for: .milliseconds(60))
                if held == left && !touches { drop(CGFloat(left), 1) }
            }
        }
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Vị trí phim")
        .accessibilityValue(label(value))
        .accessibilityAdjustableAction { nudge($0 == .increment ? 1 : -1) }
    }

    private func bubble(_ now: Double) -> some View {
        Text(label(now))
            .font(.callout.weight(.bold).monospacedDigit())
            .foregroundStyle(Palette.onAccent)
            .fixedSize()
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background {
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 2).fill(Palette.text).frame(width: 12, height: 12).rotationEffect(.degrees(45)).offset(y: 5)
                    RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Palette.text)
                }
            }
    }

    private func drag(_ x: CGFloat, _ width: CGFloat) {
        let now = Date(), share = Double(min(1, max(0, x / max(1, width))))
        if held == nil {
            Motion.tick()
            last = (x, now)
        }
        held = share
        move(share)
        guard !Motion.isReduced else { return }
        let time = max(0.008, now.timeIntervalSince(last.at)) * 1000
        let lean = min(22, max(-22, -Double(x - last.x) / time * 14))
        last = (x, now)
        withAnimation(.linear(duration: 0.12)) { tilt = lean }
        rest?.cancel()
        rest = Task {
            try? await Task.sleep(for: .milliseconds(90))
            if !Task.isCancelled { withAnimation(Motion.spring) { tilt = 0 } }
        }
    }

    private func drop(_ x: CGFloat, _ width: CGFloat) {
        let share = Double(min(1, max(0, x / max(1, width))))
        rest?.cancel()
        end(share)
        held = nil
        withAnimation(Motion.spring) { tilt = 0 }
    }
}

/// Ô sáng, tiếng lúc vuốt dọc: nền san hô dâng theo mức.
struct LevelPill: View {
    let icon: String
    let share: Double

    var body: some View {
        ZStack(alignment: .leading) {
            Rectangle().fill(.ultraThinMaterial)
            Rectangle().fill(Palette.accent).scaleEffect(x: min(1, max(0, share)), anchor: .leading)
            HStack {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold)).frame(width: 26)
                Spacer()
                Text("\(Int((share * 100).rounded()))%").font(.subheadline.weight(.bold).monospacedDigit())
            }
            .padding(.horizontal, 14)
            .shadow(color: .black.opacity(0.45), radius: 3)
        }
        .foregroundStyle(.white)
        .frame(width: 176, height: 46)
        .clipShape(Capsule())
        .transition(.scale(scale: 0.9).combined(with: .opacity))
    }
}

// MARK: - Đồng hồ đo tốc độ

/// Lucian UX/UI Prompt #277 · MIT License (c) 2026 Seokwoooo · https://lucianlabs.dev/uxui-prompt/#277
struct SpeedDial: View {
    /// Mb/s
    let speed: Double
    let isIdle: Bool

    private static let marks: [Double] = [0, 5, 10, 25, 50, 100, 200, 400]

    private var share: Double {
        for i in 0..<7 where speed < Self.marks[i + 1] {
            return (Double(i) + max(0, speed - Self.marks[i]) / (Self.marks[i + 1] - Self.marks[i])) / 7
        }
        return 1
    }

    var body: some View {
        ZStack {
            arc.stroke(Palette.thumb, style: StrokeStyle(lineWidth: 14, lineCap: .round))
            arc.trim(from: 0, to: share).stroke(Palette.accent, style: StrokeStyle(lineWidth: 14, lineCap: .round)).opacity(share > 0.004 ? 1 : 0)
            ForEach(Self.marks.indices, id: \.self) { i in
                Text(verbatim: String(Int(Self.marks[i])))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.textMuted)
                    .offset(Self.spot(i))
            }
            needle
        }
        .animation(Motion.isReduced ? nil : .easeOut(duration: 0.5), value: share)
        .animation(.easeOut(duration: 0.4), value: isIdle)
        .frame(width: 270, height: 270)
        .accessibilityHidden(true)
    }

    private static func spot(_ i: Int) -> CGSize {
        let turn: Double = -120 + 240 * Double(i) / 7
        let angle: Double = turn * Double.pi / 180
        return CGSize(width: 88 * sin(angle), height: -88 * cos(angle))
    }

    private var needle: some View {
        ZStack {
            Needle().fill(Palette.text).frame(width: 8, height: 104).offset(y: -52)
            Circle().fill(Palette.text).frame(width: 21, height: 21)
            Circle().fill(Palette.background).frame(width: 9, height: 9)
        }
        .rotationEffect(.degrees(-120 + 240 * share))
        .opacity(isIdle ? 0 : 1)
    }

    private var arc: some Shape { Circle().trim(from: 0, to: 2.0 / 3).rotation(.degrees(150)) }

    private struct Needle: Shape {
        func path(in rect: CGRect) -> Path {
            Path { p in
                p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
                p.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                p.closeSubpath()
            }
        }
    }
}
