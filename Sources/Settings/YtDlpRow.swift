import SwiftUI

/// Phiên bản yt-dlp và nút cập nhật. Chỉ cập nhật khi anh bấm, như readerPM.
struct YtDlpRow: View {
    @State private var version: String?
    @State private var working = false
    @State private var note: String?

    var body: some View {
        Button { update() } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("yt-dlp")
                    Spacer()
                    if working {
                        ProgressView()
                    } else {
                        Text(version.map { "\($0) · Cập nhật" } ?? "Cập nhật").font(.subheadline).foregroundStyle(Palette.textMuted)
                    }
                }
                if let note { Text(note).font(.footnote).foregroundStyle(Palette.textMuted) }
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(working)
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
