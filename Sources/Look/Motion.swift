import SwiftUI

/// Nhịp chuyển động lấy từ Lucian UX/UI Prompt · MIT License (c) 2026 Seokwoooo · https://lucianlabs.dev/uxui-prompt/
/// Máy đang bật Giảm chuyển động thì mọi thứ đổi ngay, không chạy hình.
@MainActor
enum Motion {
    static var isReduced: Bool { UIAccessibility.isReduceMotionEnabled }

    static func curve(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ time: Double) -> Animation? {
        isReduced ? nil : .timingCurve(a, b, c, d, duration: time)
    }

    /// `--ux-spring`: vượt quá một chút rồi về.
    static var spring: Animation? { spring(0.5) }
    static func spring(_ time: Double) -> Animation? { curve(0.34, 1.45, 0.64, 1, time) }
    /// `--ux-ease`
    static func ease(_ time: Double) -> Animation? { curve(0.2, 0.8, 0.2, 1, time) }

    static func tick() { UISelectionFeedbackGenerator().selectionChanged() }
}

/// Nét vẽ theo khung 24 x 24 của Lucian, tự co theo khung thật.
struct Stroke24: Shape {
    let points: [[CGPoint]]
    var side: CGFloat = 24

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let scale = min(rect.width, rect.height) / side
        for line in points {
            for (i, point) in line.enumerated() {
                let at = CGPoint(x: rect.minX + point.x * scale, y: rect.minY + point.y * scale)
                if i == 0 { path.move(to: at) } else { path.addLine(to: at) }
            }
        }
        return path
    }

    static let tick = Stroke24(points: [[CGPoint(x: 5.5, y: 12.5), CGPoint(x: 10, y: 17), CGPoint(x: 18.5, y: 8)]])
    static let cross = Stroke24(points: [[CGPoint(x: 7.5, y: 7.5), CGPoint(x: 16.5, y: 16.5)], [CGPoint(x: 16.5, y: 7.5), CGPoint(x: 7.5, y: 16.5)]])
}

// MARK: - Công tắc

/// Lucian UX/UI Prompt #013 · MIT License (c) 2026 Seokwoooo · https://lucianlabs.dev/uxui-prompt/#013
/// Nút giãn ra như cao su, dấu x vẽ thành dấu tích. Bấm cả dòng hoặc kéo nút đều được.
/// Không đặt chung cho cả app: công tắc nằm trong menu của hệ thống phải giữ kiểu thường.
struct LucianSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration) }

    private struct Row: View {
        let configuration: ToggleStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled
        @State private var stretches = false
        @State private var drag: CGFloat?

        private var isOn: Bool { configuration.isOn }

        var body: some View {
            HStack(spacing: 12) {
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                plate
            }
            .contentShape(Rectangle())
            .onTapGesture { set(!isOn) }
            .opacity(isEnabled ? 1 : 0.45)
            .accessibilityRepresentation {
                Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
            }
        }

        private var plate: some View {
            let left = drag.map { min(29, max(3, (isOn ? 29 : 3) + $0)) } ?? (stretches ? (isOn ? 18 : 3) : (isOn ? 29 : 3))
            let width = drag.map { min(55 - left, 26 + min(8, abs($0) * 0.25)) } ?? (stretches ? 37 : 26)
            return ZStack(alignment: .leading) {
                Capsule().fill(Palette.thumb)
                Capsule().fill(Palette.accent).opacity(isOn ? 1 : 0).animation(Motion.ease(0.45), value: isOn)
                Capsule()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                    .overlay {
                        ZStack {
                            Stroke24.cross.trim(from: isOn ? 1 : 0, to: 1)
                                .stroke(Color(hex: 0x8E857F), style: StrokeStyle(lineWidth: 2.1, lineCap: .round, lineJoin: .round))
                            Stroke24.tick.trim(from: 0, to: isOn ? 1 : 0)
                                .stroke(Color(hex: 0xB23F38), style: StrokeStyle(lineWidth: 2.1, lineCap: .round, lineJoin: .round))
                        }
                        .frame(width: 15, height: 15)
                        .animation(Motion.ease(0.35)?.delay(0.1), value: isOn)
                    }
                    .frame(width: width, height: 26)
                    .offset(x: left)
            }
            .frame(width: 58, height: 32)
            .animation(Motion.spring, value: isOn)
            .animation(Motion.ease(0.25), value: stretches)
            .contentShape(Rectangle().inset(by: -6))
            .gesture(DragGesture(minimumDistance: 8).onChanged { drag = $0.translation.width }.onEnded { move in
                let at = (isOn ? 29 : 3) + move.translation.width
                withAnimation(Motion.spring) { drag = nil }
                if (at > 16) != isOn { set(at > 16) }
            })
        }

        private func set(_ on: Bool) {
            Motion.tick()
            configuration.isOn = on
            guard !Motion.isReduced else { return }
            stretches = true
            Task {
                try? await Task.sleep(for: .milliseconds(170))
                stretches = false
            }
        }
    }
}

/// Lucian UX/UI Prompt #014 · MIT License (c) 2026 Seokwoooo · https://lucianlabs.dev/uxui-prompt/#014
/// Dấu chọn: nền nở ra trước, nét tích vẽ sau.
struct CheckDot: View {
    let isOn: Bool
    var size: CGFloat = 26

    var body: some View {
        ZStack {
            Circle().strokeBorder(Palette.text.opacity(isOn ? 0 : 0.28), lineWidth: 2)
            Circle().fill(Palette.accent).scaleEffect(isOn ? 1 : 0.001).animation(Motion.spring(0.45), value: isOn)
            Stroke24.tick.trim(from: 0, to: isOn ? 1 : 0)
                .stroke(Palette.onAccent, style: StrokeStyle(lineWidth: size * 0.107, lineCap: .round, lineJoin: .round))
                .padding(size * 0.12)
                .animation(isOn ? Motion.ease(0.35)?.delay(0.12) : Motion.ease(0.2), value: isOn)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Thanh chọn

/// Lucian UX/UI Prompt #039 (viên thuốc) và #416 (ô vuông) · MIT License (c) 2026 Seokwoooo ·
/// https://lucianlabs.dev/uxui-prompt/#039 https://lucianlabs.dev/uxui-prompt/#416
/// Kiểu ô vuông: mép đi trước chạy nhanh, mép sau đuổi theo nên ô giãn ra giữa đường.
struct SlideTabs<Item: Hashable>: View {
    enum Look { case pill, box }

    let items: [Item]
    @Binding var picked: Item
    var look = Look.box
    let name: (Item) -> String

    @State private var left: CGFloat = 0
    @State private var right: CGFloat = 0
    @State private var isPlaced = false

    private var place: Int { items.firstIndex(of: picked) ?? 0 }
    private var gap: CGFloat { look == .pill ? 5 : 4 }
    private func shape(_ radius: CGFloat) -> RoundedRectangle { RoundedRectangle(cornerRadius: look == .pill ? 100 : radius, style: .continuous) }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.self) { item in
                let isOn = item == picked
                Button {
                    guard !isOn else { return }
                    Motion.tick()
                    picked = item
                } label: {
                    Text(name(item))
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: look == .pill ? 44 : 40)
                        .foregroundStyle(isOn ? Palette.onAccent : Palette.textMuted)
                        .animation(Motion.ease(0.3), value: isOn)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .background {
            GeometryReader { room in
                let step = room.size.width / CGFloat(max(1, items.count))
                shape(10)
                    .fill(Palette.accentButton)
                    .shadow(color: .black.opacity(0.45), radius: 6, y: 4)
                    .padding(.leading, max(0, left * step))
                    .padding(.trailing, max(0, right * step))
            }
        }
        .padding(gap)
        .background(look == .pill ? Palette.surface : Palette.surfaceRaised, in: shape(14))
        .overlay(shape(14).strokeBorder(Palette.text.opacity(0.1)))
        .onAppear { settle(from: place) }
        .onChange(of: place) { from, _ in settle(from: from) }
        .onChange(of: items.count) { settle(from: place) }
    }

    private func settle(from: Int) {
        let goesRight = place > from, l = CGFloat(place), r = CGFloat(items.count - 1 - place)
        guard isPlaced else {
            isPlaced = true
            left = l
            right = r
            return
        }
        if look == .pill {
            withAnimation(Motion.spring) { left = l; right = r }
        } else {
            withAnimation(Motion.curve(0.3, 1.25, 0.45, 1, goesRight ? 0.55 : 0.32)) { left = l }
            withAnimation(Motion.curve(0.3, 1.25, 0.45, 1, goesRight ? 0.32 : 0.55)) { right = r }
        }
    }
}

// MARK: - Danh sách trượt vào

/// Lúc đổi nguồn phim, các dòng trượt vào lần lượt. Chỉ tính trong nửa giây đầu, cuộn xuống thì không chạy lại.
@MainActor
final class Wave {
    private(set) var direction: CGFloat = 0
    private var at = Date.distantPast

    func start(_ direction: CGFloat) {
        self.direction = direction
        at = Date()
    }

    var isFresh: Bool { !Motion.isReduced && Date().timeIntervalSince(at) < 0.5 }
}

private struct WaveKey: EnvironmentKey { static let defaultValue: Wave? = nil }

extension EnvironmentValues {
    var wave: Wave? {
        get { self[WaveKey.self] }
        set { self[WaveKey.self] = newValue }
    }
}

/// Lucian UX/UI Prompt #039 · MIT License (c) 2026 Seokwoooo · https://lucianlabs.dev/uxui-prompt/#039
struct SlideIn<Content: View>: View {
    let index: Int
    @ViewBuilder let content: () -> Content
    @Environment(\.wave) private var wave
    @State private var isIn = false
    @State private var isLate = false

    var body: some View {
        let waits = !isIn && !isLate && index < 10 && wave?.isFresh == true
        content()
            .offset(x: waits ? 260 * (wave?.direction ?? 1) : 0)
            .opacity(waits ? 0 : 1)
            .onAppear {
                guard wave?.isFresh == true, index < 10 else { return isLate = true }
                withAnimation(.timingCurve(0.34, 1.3, 0.64, 1, duration: 0.55).delay(Double(index) * 0.045)) { isIn = true }
            }
    }
}
