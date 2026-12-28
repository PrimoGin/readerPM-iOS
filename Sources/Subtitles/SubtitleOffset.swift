import SwiftUI

/// Chữ lệch tiếng bao nhiêu, nhớ riêng cho từng phụ đề của từng phim. Mili giây; dương là chữ hiện muộn hơn.
enum SubtitleOffset {
    private static let key = "subtitle.offsets"
    private static let limit = 200
    static let most: Int64 = 600_000

    static func load(_ name: String) -> Int64 {
        Int64((UserDefaults.standard.dictionary(forKey: key)?[name] as? [Double])?.first ?? 0)
    }

    /// Cất kèm lúc chỉnh, để bỏ bớt cái cũ nhất khi đã nhiều.
    static func save(_ value: Int64, _ name: String) {
        var all = UserDefaults.standard.dictionary(forKey: key) as? [String: [Double]] ?? [:]
        all[name] = value == 0 ? nil : [Double(value), Date().timeIntervalSince1970]
        while all.count > limit, let oldest = all.min(by: { ($0.value.last ?? 0) < ($1.value.last ?? 0) }) { all[oldest.key] = nil }
        UserDefaults.standard.set(all, forKey: key)
    }

    /// File đổi tên: giờ đã chỉnh đi theo.
    static func moved(from old: String, to new: String) {
        var all = UserDefaults.standard.dictionary(forKey: key) as? [String: [Double]] ?? [:]
        for (name, value) in all where name.hasSuffix(old) {
            all[name] = nil
            all[name.dropLast(old.count) + new] = value
        }
        UserDefaults.standard.set(all, forKey: key)
    }

    /// "Đúng giờ gốc", "Muộn 1,5 giây".
    static func words(_ value: Int64) -> String {
        guard value != 0 else { return "Đúng giờ gốc" }
        let seconds = String(format: "%.1f", Double(abs(value)) / 1000).replacingOccurrences(of: ".", with: ",")
        return (value > 0 ? "Muộn " : "Sớm ") + seconds + " giây"
    }
}

/// Hàng nút chỉnh chữ sớm hay muộn trong bảng Phụ đề. Giữ tay thì chạy liên tục.
struct SubtitleOffsetRow: View {
    let subtitles: SubtitleModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(SubtitleOffset.words(subtitles.offset)).monospacedDigit()
                Spacer()
                if subtitles.offset != 0 {
                    Button("Về gốc") { subtitles.offset = 0 }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.tabActive)
                        .frame(minHeight: 44)
                }
            }
            .frame(minHeight: 44)
            HStack(spacing: 6) {
                step("−0,5", -500, "Sớm hơn nửa giây")
                step("−0,1", -100, "Sớm hơn một phần mười giây")
                step("+0,1", 100, "Muộn hơn một phần mười giây")
                step("+0,5", 500, "Muộn hơn nửa giây")
            }
            Text("Chữ hiện sau lời nói thì bấm trừ, hiện trước lời nói thì bấm cộng.")
                .font(.footnote)
                .foregroundStyle(Palette.textMuted)
        }
    }

    private func step(_ text: String, _ change: Int64, _ label: String) -> some View {
        Button { subtitles.offset += change } label: {
            Text(text)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }
}
