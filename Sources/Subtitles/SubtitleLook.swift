import SwiftUI
import UIKit

/// Kiểu chữ phụ đề: màu, phông, nét, viền, bóng, nền. Dùng chung cho mọi phim, cùng các lựa chọn với bản Android.
struct SubtitleLook: Codable, Equatable {
    var color = 0xFFFFFF
    /// Tên phông trong gói app; trống là phông của máy.
    var font = ""
    var isBold = true
    /// 0 không, 1 vừa, 2 dày.
    var outline = 1
    /// 0 không, 1 nhẹ, 2 đậm.
    var shadow = 1
    /// Nền đen sau chữ, 0 tới 1.
    var back = 0.0

    static let colors: [(name: String, value: Int)] = [
        ("Trắng", 0xFFFFFF), ("Vàng", 0xFFE45C), ("Xanh trời", 0xA8E6FF), ("Xanh lá", 0x9BF6A5), ("Hồng", 0xFFB3D1), ("Cam", 0xFFB366), ("Xám", 0xD0D0D0),
    ]
    static let fonts: [(name: String, value: String)] = [
        ("Của máy", ""), ("Be Vietnam", "BeVietnamPro-SemiBold"), ("Nunito", "Nunito-Bold"), ("Lora", "Lora-SemiBold"), ("Oswald", "Oswald-Medium"),
        ("Viết tay", "PatrickHand-Regular"),
    ]
    static let outlines = ["Không", "Vừa", "Dày"], shadows = ["Không", "Nhẹ", "Đậm"]

    func uiFont(_ size: CGFloat, heavy: Bool) -> UIFont {
        if !font.isEmpty, let own = UIFont(name: font, size: size) { return own }
        return .systemFont(ofSize: size, weight: !isBold ? .regular : heavy ? .bold : .semibold)
    }

    /// Các tuỳ chọn cùng nghĩa của VLC, cho phụ đề nằm trong phim. VLC không dùng được phông trong gói app.
    var options: [String] {
        guard self != SubtitleLook() else { return [] }
        return [
            "--freetype-color=\(color)", isBold ? "--freetype-bold" : "--no-freetype-bold",
            "--freetype-background-opacity=\(Int((back * 255).rounded()))",
            "--freetype-outline-thickness=\([0, 4, 6][min(2, max(0, outline))])", "--freetype-outline-opacity=\(outline == 0 ? 0 : 255)",
            "--freetype-shadow-opacity=\([0, 160, 255][min(2, max(0, shadow))])",
        ]
    }
}

/// Một câu phụ đề. SwiftUI không vẽ được viền chữ nên tự vẽ: viền và bóng nằm dưới, chữ nằm trên.
struct SubtitleLine: UIViewRepresentable {
    let text: String
    let size: CGFloat
    var heavy = true
    let look: SubtitleLook

    func makeUIView(context: Context) -> Canvas {
        let view = Canvas()
        view.isOpaque = false
        view.isUserInteractionEnabled = false
        view.contentMode = .redraw
        view.isAccessibilityElement = true
        view.accessibilityTraits = .staticText
        return view
    }

    func updateUIView(_ view: Canvas, context: Context) { view.show(text, size, heavy, look) }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Canvas, context: Context) -> CGSize? {
        uiView.show(text, size, heavy, look)
        return uiView.fit(proposal.width.map { $0.isFinite ? $0 : 2000 } ?? 2000)
    }

    final class Canvas: UIView {
        private var text = "", size: CGFloat = 0, heavy = true, look = SubtitleLook()
        private var margin: CGFloat { size * 0.24 }

        func show(_ text: String, _ size: CGFloat, _ heavy: Bool, _ look: SubtitleLook) {
            guard text != self.text || size != self.size || heavy != self.heavy || look != self.look else { return }
            (self.text, self.size, self.heavy, self.look) = (text, size, heavy, look)
            accessibilityLabel = text
            setNeedsDisplay()
        }

        private func words(_ extra: [NSAttributedString.Key: Any]) -> NSAttributedString {
            let place = NSMutableParagraphStyle()
            place.alignment = .center
            place.lineBreakMode = .byWordWrapping
            var all: [NSAttributedString.Key: Any] = [.font: look.uiFont(size, heavy: heavy), .paragraphStyle: place]
            all.merge(extra) { $1 }
            return NSAttributedString(string: text, attributes: all)
        }

        /// SwiftUI làm tròn khung xuống từng điểm ảnh: thiếu một phần ba điểm là chữ xuống thêm dòng rồi mất dòng cuối. Nên chừa ra 2 điểm.
        func fit(_ width: CGFloat) -> CGSize {
            let box = measure(width - margin * 2 - 2)
            return CGSize(width: min(width, ceil(box.width + margin * 2) + 2), height: ceil(box.height + margin) + 1)
        }

        private func measure(_ width: CGFloat) -> CGSize {
            words([:]).boundingRect(with: CGSize(width: max(20, width), height: 4000), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).size
        }

        /// Khung cỡ này có đủ chỗ cho cả câu không.
        func holds(_ size: CGSize) -> Bool { measure(size.width - margin * 2).height <= size.height - margin + 0.5 }

        override func draw(_ rect: CGRect) {
            guard let pen = UIGraphicsGetCurrentContext(), !text.isEmpty else { return }
            let room = bounds.insetBy(dx: margin, dy: margin / 2), how: NSStringDrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
            if look.back > 0 {
                UIColor.black.withAlphaComponent(look.back).setFill()
                UIBezierPath(roundedRect: bounds, cornerRadius: size * 0.2).fill()
            }
            pen.setLineJoin(.round)
            let far = [0, 0.05, 0.09][min(2, max(0, look.shadow))] * size
            let shade = UIColor.black.withAlphaComponent(look.shadow == 2 ? 1 : 0.63)
            let color = UIColor(Color(hex: UInt32(look.color)))
            pen.saveGState()
            if look.shadow > 0 { pen.setShadow(offset: CGSize(width: far, height: far), blur: far * 1.6, color: shade.cgColor) }
            if look.outline > 0 {
                // Nét vẽ rộng tính theo phần trăm cỡ chữ, một nửa nằm khuất dưới thân chữ.
                words([.strokeWidth: look.outline == 2 ? 18 : 10, .strokeColor: UIColor.black, .foregroundColor: UIColor.black]).draw(with: room, options: how, context: nil)
                pen.restoreGState()
                pen.saveGState()
            }
            var body: [NSAttributedString.Key: Any] = [.foregroundColor: color]
            // Phông trong gói chỉ có một nét: đậm thì tô dày thêm.
            if look.isBold && !look.font.isEmpty { body.merge([.strokeWidth: -3, .strokeColor: color]) { $1 } }
            words(body).draw(with: room, options: how, context: nil)
            pen.restoreGState()
        }
    }
}

/// Bảng chọn kiểu chữ; dùng trong trình phát và trong Cài đặt.
struct SubtitleLookRows: View {
    /// Phụ đề đang xem là loại nằm trong phim, do VLC vẽ.
    var isInside = false

    var body: some View {
        @Bindable var style = SubtitleStyle.shared
        VStack(alignment: .leading, spacing: 6) {
            SubtitleLine(text: "Hôm nay trời đẹp quá,\nmình đi dạo nhé!", size: 20, look: style.look)
                .frame(maxWidth: .infinity, minHeight: 96)
                .background(LinearGradient(colors: [Color(hex: 0x7C8FA6), Color(hex: 0x39506B)], startPoint: .top, endPoint: .bottom),
                            in: RoundedRectangle(cornerRadius: 12))
                .accessibilityLabel("Chữ mẫu")
            label("Màu chữ")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 4)], spacing: 4) {
                ForEach(SubtitleLook.colors, id: \.value) { one in
                    Button { style.look.color = one.value } label: {
                        Circle().fill(Color(hex: UInt32(one.value))).frame(width: 28, height: 28)
                            .padding(6)
                            .overlay(Circle().strokeBorder(style.look.color == one.value ? Palette.tabActive : .clear, lineWidth: 2.5))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(one.name)
                    .accessibilityAddTraits(style.look.color == one.value ? .isSelected : [])
                }
            }
            if !isInside {
                label("Phông")
                grid(SubtitleLook.fonts.map(\.name), SubtitleLook.fonts.firstIndex { $0.value == style.look.font } ?? 0, least: 100,
                     font: { SubtitleLook.fonts[$0].value.isEmpty ? .subheadline : .custom(SubtitleLook.fonts[$0].value, size: 15) }) {
                    style.look.font = SubtitleLook.fonts[$0].value
                }
            }
            label("Nét")
            grid(["Thường", "Đậm"], style.look.isBold ? 1 : 0) { style.look.isBold = $0 == 1 }
            label("Viền đen")
            grid(SubtitleLook.outlines, style.look.outline) { style.look.outline = $0 }
            label("Đổ bóng")
            grid(SubtitleLook.shadows, style.look.shadow) { style.look.shadow = $0 }
            label("Nền đen \(Int((style.look.back * 100).rounded()))%")
            Slider(value: $style.look.back, in: 0...1, step: 0.25) { Text("Nền đen") }.tint(Palette.accent).frame(minHeight: 44)
            if style.look != SubtitleLook() {
                Button("Về kiểu chữ thường") { style.look = SubtitleLook() }.foregroundStyle(Palette.tabActive).frame(minHeight: 44)
            }
        }
        .buttonStyle(.plain)
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(Palette.textMuted).padding(.top, 6).accessibilityAddTraits(.isHeader)
    }

    private func grid(_ names: [String], _ picked: Int, least: CGFloat = 74, font: @escaping (Int) -> Font = { _ in .subheadline },
                      choose: @escaping (Int) -> Void) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: least), spacing: 6)], spacing: 6) {
            ForEach(names.indices, id: \.self) { i in
                Button { choose(i) } label: {
                    Text(names[i])
                        .font(font(i))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(i == picked ? Palette.onAccent : Palette.text)
                        .background(i == picked ? Palette.accentButton : Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                }
                .accessibilityAddTraits(i == picked ? .isSelected : [])
            }
        }
    }
}

/// Cài đặt → Phụ đề → Kiểu chữ.
struct SubtitleLookScreen: View {
    var body: some View {
        SettingsPage(title: "Kiểu chữ phụ đề") {
            SubtitleLookRows()
            Text("Dùng cho mọi phim. Phụ đề nằm sẵn trong phim cũng theo màu, viền, bóng và nền; riêng phông thì giữ của trình phát.")
                .font(.footnote)
                .foregroundStyle(Palette.textMuted)
        }
    }
}
