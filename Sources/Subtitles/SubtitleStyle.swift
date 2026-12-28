import Observation
import SwiftUI

/// Cỡ và chỗ đứng của chữ phụ đề, dùng chung cho mọi phim.
@MainActor
@Observable
final class SubtitleStyle {
    static let shared = SubtitleStyle()

    static let sizes = 0.6...2.4
    static let heights = 0.0...0.8

    /// 1 là cỡ thường.
    var size = UserDefaults.standard.object(forKey: "subtitle.size") as? Double ?? 1 {
        didSet {
            UserDefaults.standard.set(size, forKey: "subtitle.size")
            changed()
        }
    }
    /// Nhấc chữ lên bao nhiêu phần chiều cao màn hình; 0 là sát đáy.
    var height = UserDefaults.standard.object(forKey: "subtitle.height") as? Double ?? 0 {
        didSet {
            UserDefaults.standard.set(height, forKey: "subtitle.height")
            changed()
        }
    }
    /// Màu, phông, viền, bóng, nền.
    var look = UserDefaults.standard.data(forKey: "subtitle.look").flatMap { try? JSONDecoder().decode(SubtitleLook.self, from: $0) } ?? SubtitleLook() {
        didSet {
            guard look != oldValue else { return }
            UserDefaults.standard.set(try? JSONEncoder().encode(look), forKey: "subtitle.look")
            changed()
        }
    }
    /// Vừa chỉnh: hiện một câu mẫu nếu phim đang không có câu nào.
    private(set) var isTrying = false
    /// Tăng khi chỉnh xong, để trình phát áp vào phụ đề có sẵn trong phim.
    private(set) var settled = 0

    @ObservationIgnored private var wait: Task<Void, Never>?

    var isUsual: Bool { abs(size - 1) < 0.01 && height < 0.01 }

    func reset() {
        size = 1
        height = 0
    }

    private func changed() {
        isTrying = true
        wait?.cancel()
        wait = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            isTrying = false
            settled += 1
        }
    }

    /// Tuỳ chọn tương ứng của VLC; chỉ nhận lúc mở phim. `picture`: chiều cao hình trên màn, tính bằng điểm ảnh.
    func options(picture: Double) -> [String] {
        guard !isUsual else { return look.options }
        return look.options + ["--sub-text-scale=\(Int((size * 100).rounded()))", "--sub-margin=\(Int((height * picture).rounded()))"]
    }
}

/// Hai thanh kéo trong bảng Phụ đề.
struct SubtitleStyleRows: View {
    /// Phụ đề đang xem là loại nằm trong phim, do VLC vẽ.
    let isInside: Bool

    var body: some View {
        @Bindable var style = SubtitleStyle.shared
        VStack(alignment: .leading, spacing: 4) {
            row("Cỡ chữ", "\(Int((style.size * 100).rounded()))%") {
                Slider(value: $style.size, in: SubtitleStyle.sizes, step: 0.1) { Text("Cỡ chữ") } minimumValueLabel: {
                    Image(systemName: "textformat.size.smaller")
                } maximumValueLabel: {
                    Image(systemName: "textformat.size.larger")
                }
            }
            row("Vị trí", style.height < 0.01 ? "Sát đáy" : "Cao hơn \(Int((style.height * 100).rounded()))%") {
                Slider(value: $style.height, in: SubtitleStyle.heights, step: 0.02) { Text("Vị trí") } minimumValueLabel: {
                    Image(systemName: "arrow.down.to.line")
                } maximumValueLabel: {
                    Image(systemName: "arrow.up.to.line")
                }
            }
            if !style.isUsual {
                Button("Về cỡ và chỗ ban đầu") { style.reset() }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.tabActive)
                    .frame(minHeight: 44)
            }
            if isInside {
                Text("Phụ đề nằm trong phim: chỉnh xong, phim nạp lại vài giây rồi mới đổi. Phụ đề dạng ảnh có thể không đổi cỡ được.")
                    .font(.footnote)
                    .foregroundStyle(Palette.textMuted)
            }
        }
        .tint(Palette.accent)
    }

    private func row(_ name: String, _ value: String, @ViewBuilder _ slider: () -> some View) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(name)
                Spacer()
                Text(value).foregroundStyle(Palette.textMuted).monospacedDigit()
            }
            slider().frame(minHeight: 44)
        }
        .padding(.top, 6)
    }
}
