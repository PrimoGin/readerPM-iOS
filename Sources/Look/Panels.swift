import SwiftUI

// MARK: - Bảng việc của một phim

/// Lucian UX/UI Prompt #336 · MIT License (c) 2026 Seokwoooo · https://lucianlabs.dev/uxui-prompt/#336
/// Bảng trượt từ dưới lên, kéo xuống là đóng. Bên trong đặt các `Button` như trong menu; bấm nút nào thì bảng đóng rồi nút mới chạy,
/// nên nút mở thêm hộp thoại hay màn khác đều được.
struct ActionSheet<Content: View>: View {
    let title: String
    var note = ""
    @ViewBuilder let content: () -> Content

    @Environment(\.dismiss) private var dismiss
    @State private var height: CGFloat = 260

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.headline).lineLimit(2).truncationMode(.middle).secret().accessibilityAddTraits(.isHeader)
                if !note.isEmpty { Text(note).font(.footnote).foregroundStyle(Palette.textMuted).padding(.top, 2) }
                VStack(alignment: .leading, spacing: 0, content: content)
                    .labelStyle(TileLabel())
                    .buttonStyle(ClosingButton(close: { dismiss() }))
                    .padding(.top, 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 12)
            .background { GeometryReader { room in Color.clear.onAppear { height = room.size.height }.onChange(of: room.size.height) { height = room.size.height } } }
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(Palette.text)
        .presentationDetents([.height(min(height, 620))])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .presentationBackground(Palette.surface)
    }
}

/// Biểu tượng nằm trong ô vuông bo góc nền san hô nhạt.
private struct TileLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 13) {
            configuration.icon
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.tabActive)
                .frame(width: 34, height: 34)
                .background(Palette.accent.opacity(0.2), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            configuration.title.multilineTextAlignment(.leading)
        }
    }
}

private struct ClosingButton: PrimitiveButtonStyle {
    let close: @MainActor () -> Void

    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role) {
            close()
            Task {
                try? await Task.sleep(for: .milliseconds(420))
                configuration.trigger()
            }
        } label: {
            configuration.label
                .foregroundStyle(configuration.role == .destructive ? Palette.tabActive : Palette.text)
                .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressIn(scale: 0.98))
    }
}

// MARK: - Nút Thêm

/// Lucian UX/UI Prompt #475 · MIT License (c) 2026 Seokwoooo · https://lucianlabs.dev/uxui-prompt/#475
/// Nút giãn ra thành menu, dấu cộng xoay thành dấu nhân. Làm xong thì nút báo một chữ rồi về như cũ.
struct MorphMenu: View {
    struct Item: Identifiable {
        let name: String
        let icon: String
        let action: @MainActor () -> Void
        var id: String { name }
    }

    let items: [Item]
    /// Khác nil thì nút hiện chữ này với dấu tích.
    @Binding var done: String?

    @State private var isOpen = false
    private let shut = CGSize(width: 98, height: 44)

    var body: some View {
        let size = isOpen ? CGSize(width: 252, height: 54 + CGFloat(items.count) * 48) : CGSize(width: done == nil ? shut.width : 164, height: shut.height)
        Color.clear
            .frame(width: done == nil ? shut.width : 164, height: shut.height)
            .overlay(alignment: .topTrailing) {
                ZStack(alignment: .topLeading) {
                    if isOpen { rows }
                    header
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .background(Palette.surfaceRaised)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Palette.text.opacity(0.18)))
                .shadow(color: .black.opacity(isOpen ? 0.6 : 0.25), radius: isOpen ? 24 : 3, y: isOpen ? 16 : 1)
                .background {
                    // Chạm ra ngoài là đóng.
                    if isOpen {
                        Color.black.opacity(0.001).frame(width: 3000, height: 3000).onTapGesture { set(false) }.accessibilityHidden(true)
                    }
                }
            }
            .task(id: done) {
                guard done != nil else { return }
                try? await Task.sleep(for: .seconds(1.9))
                if !Task.isCancelled { withAnimation(Motion.ease(0.35)) { done = nil } }
            }
    }

    private var header: some View {
        Button { set(!isOpen) } label: {
            HStack(spacing: 8) {
                ZStack {
                    Circle().fill(done != nil ? Palette.accent2 : isOpen ? Palette.thumb : Palette.accent)
                    Image(systemName: "plus").font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(isOpen ? Palette.text : Palette.onAccent)
                        .opacity(done == nil ? 1 : 0)
                    Stroke24.tick.trim(from: 0, to: done == nil ? 0 : 1)
                        .stroke(Palette.onAccent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .padding(3)
                }
                .frame(width: 20, height: 20)
                .rotationEffect(.degrees(isOpen ? 135 : done != nil ? 360 : 0))
                Text(done ?? "Thêm").font(.subheadline.weight(.semibold)).lineLimit(1).contentTransition(.opacity)
            }
            .padding(.leading, 12)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(Motion.curve(0.34, 1.7, 0.5, 1, 0.55), value: isOpen)
        .animation(Motion.curve(0.34, 1.7, 0.5, 1, 0.55), value: done)
        .accessibilityLabel("Thêm phim hoặc nguồn")
        .accessibilityValue(isOpen ? "đang mở" : "")
    }

    private var rows: some View {
        VStack(spacing: 1) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                Row(index: i) {
                    Button {
                        set(false)
                        Task {
                            try? await Task.sleep(for: .milliseconds(Motion.isReduced ? 0 : 260))
                            item.action()
                        }
                    } label: { Label(item.name, systemImage: item.icon).labelStyle(TileLabel()).font(.subheadline.weight(.semibold)).padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 47, alignment: .leading) }
                        .buttonStyle(PressIn(scale: 0.98))
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 46)
        .frame(width: 252)
    }

    private struct Row<Content: View>: View {
        let index: Int
        @ViewBuilder let content: () -> Content
        @State private var isIn = false

        var body: some View {
            content()
                .scaleEffect(isIn ? 1 : 0.97)
                .offset(y: isIn ? 0 : -8)
                .opacity(isIn ? 1 : 0)
                .onAppear { withAnimation(Motion.curve(0.34, 1.5, 0.5, 1, 0.5)?.delay(0.11 + Double(index) * 0.045)) { isIn = true } }
        }
    }

    private func set(_ open: Bool) {
        Motion.tick()
        withAnimation(open ? Motion.curve(0.32, 1.28, 0.5, 1, 0.54) : Motion.curve(0.4, 0, 0.25, 1.1, 0.46)) { isOpen = open }
    }
}

// MARK: - Về đầu trang

/// Để riêng ra: cuộn thì chỉ cái nút vẽ lại, không vẽ lại cả danh sách.
@MainActor
@Observable
private final class TopPlace {
    var shows = false
    var share: CGFloat = 0
    @ObservationIgnored var room: CGFloat = 1

    func moved(_ frame: CGRect) {
        let gone = -frame.minY, rest = max(1, frame.height - room), now = min(1, max(0, gone / rest))
        if abs(now - share) > 0.004 || now == 0 { share = now }
        let should = gone > 420
        if should != shows { withAnimation(Motion.spring) { shows = should } }
    }
}

/// Khung cuộn có nút tên lửa đưa về đầu trang; vòng quanh nút cho biết đang ở đâu trong danh sách.
/// Lucian UX/UI Prompt #343 · MIT License (c) 2026 Seokwoooo · https://lucianlabs.dev/uxui-prompt/#343
struct TopScroll<Content: View>: View {
    private let content: Content
    @State private var place = TopPlace()

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                content
                    .background {
                        GeometryReader { frame in
                            Color.clear.onChange(of: frame.frame(in: .named("cuon")), initial: true) { place.moved(frame.frame(in: .named("cuon"))) }
                        }
                    }
                    .id("dau")
            }
            .coordinateSpace(name: "cuon")
            .background { GeometryReader { room in Color.clear.onChange(of: room.size.height, initial: true) { place.room = room.size.height } } }
            .overlay(alignment: .bottomTrailing) {
                TopButton(place: place) {
                    withAnimation(Motion.isReduced ? nil : .timingCurve(0.65, 0, 0.35, 1, duration: 0.8)) { reader.scrollTo("dau", anchor: .top) }
                }
                .padding(.trailing, 16)
                .padding(.bottom, 18)
            }
        }
    }
}

private struct TopButton: View {
    let place: TopPlace
    let action: () -> Void
    @State private var flies = false

    var body: some View {
        let isUp = place.shows || flies
        Button {
            guard !flies else { return }
            action()
            guard !Motion.isReduced else { return }
            withAnimation(.timingCurve(0.6, 0, 0.8, 0.4, duration: 0.8)) { flies = true }
            Task {
                try? await Task.sleep(for: .milliseconds(950))
                flies = false
            }
        } label: {
            ZStack {
                Circle().fill(Palette.text)
                Circle().trim(from: 0, to: place.share).stroke(Palette.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90)).padding(1.5)
                Image(systemName: "arrow.up").font(.system(size: 19, weight: .bold)).foregroundStyle(Palette.background).opacity(flies ? 0 : 1)
                if flies {
                    Rocket().frame(width: 52, height: 52).transition(.asymmetric(insertion: .identity, removal: .opacity)).modifier(Launch())
                }
            }
            .frame(width: 52, height: 52)
            .shadow(color: .black.opacity(0.5), radius: 12, y: 8)
        }
        .buttonStyle(PressIn(scale: 0.92))
        .opacity(isUp ? 1 : 0)
        .scaleEffect(isUp ? 1 : 0.6)
        .offset(y: isUp ? 0 : 20)
        .allowsHitTesting(isUp)
        .accessibilityHidden(!isUp)
        .accessibilityLabel("Về đầu trang")
    }

    private struct Launch: ViewModifier {
        @State private var gone = false
        func body(content: Content) -> some View {
            content.offset(y: gone ? -260 : 0).onAppear { withAnimation(.timingCurve(0.6, 0, 0.8, 0.4, duration: 0.8).delay(0.08)) { gone = true } }
        }
    }

    private struct Rocket: View {
        var body: some View {
            ZStack {
                Capsule().fill(Color(hex: 0xFF922B)).frame(width: 6, height: 12).offset(y: 11)
                Path { p in
                    p.move(to: CGPoint(x: 26, y: 13))
                    p.addQuadCurve(to: CGPoint(x: 30, y: 29), control: CGPoint(x: 31, y: 19))
                    p.addLine(to: CGPoint(x: 22, y: 29))
                    p.addQuadCurve(to: CGPoint(x: 26, y: 13), control: CGPoint(x: 21, y: 19))
                    p.move(to: CGPoint(x: 22, y: 26)); p.addLine(to: CGPoint(x: 18.5, y: 32)); p.addLine(to: CGPoint(x: 22.5, y: 32)); p.closeSubpath()
                    p.move(to: CGPoint(x: 30, y: 26)); p.addLine(to: CGPoint(x: 33.5, y: 32)); p.addLine(to: CGPoint(x: 29.5, y: 32)); p.closeSubpath()
                }
                .fill(Palette.background)
                Circle().fill(Palette.accent).frame(width: 4.6, height: 4.6).offset(y: -4)
            }
        }
    }
}

// MARK: - Ô nhập có dấu x

extension View {
    /// Có chữ thì hiện dấu x cuối ô, bấm là xoá hết mà bàn phím vẫn mở. Đặt ngay trên `TextField`, trước khi vẽ khung.
    func clearable(_ text: Binding<String>) -> some View {
        HStack(spacing: 0) {
            self
            if !text.wrappedValue.isEmpty {
                Button { text.wrappedValue = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(Palette.textMuted)
                        .frame(width: 40, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, -12)
                .accessibilityLabel("Xoá chữ")
            }
        }
    }
}
