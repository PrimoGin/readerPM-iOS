import SwiftUI

/// Phiên bản yt-dlp và nút cập nhật. Chỉ cập nhật khi anh bấm, như readerPM.
struct YtDlpRow: View {
    @State private var version: String?
    @State private var working = false
    @State private var note: String?

    var body: some View {
        SettingButton(icon: "arrow.triangle.2.circlepath", title: "yt-dlp",
                      note: note ?? version.map { "Đang dùng bản \($0). Bấm để tìm bản mới" } ?? "Bộ đọc phim của các trang web. Bấm để tìm bản mới",
                      isBusy: working) { update() }
    }

    private func update() {
        working = true
        note = nil
        Task {
            do {
                if let new = try await YtDlp.shared.update() {
                    version = new
                    note = "Đã tải bản \(new). Tắt hẳn app rồi mở lại để dùng."
                } else {
                    version = try await YtDlp.shared.version()
                    note = "Đang là bản mới nhất."
                }
            } catch {
                note = errorText(error) ?? "Bị ngắt."
            }
            working = false
        }
    }
}
