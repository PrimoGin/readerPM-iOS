import SwiftUI

/// Tấm thông tin phim: giữ tay vào phim, chọn "Thông tin phim".
struct MovieSheet: View {
    struct Subject: Identifiable {
        let code: String
        let film: String
        let play: @MainActor () -> Void
        var id: String { code }
    }

    let subject: Subject

    @Environment(\.dismiss) private var dismiss
    @State private var info: MovieInfo?
    @State private var working = true
    @State private var note: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let info { content(info) }
                    if working { ProgressView().frame(maxWidth: .infinity).padding(.top, info == nil ? 80 : 0) }
                    if let note { Text(note).font(.subheadline).foregroundStyle(Palette.textMuted) }
                }
                .foregroundStyle(Palette.text)
                .padding(20)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle(subject.code)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Tra lại", systemImage: "arrow.clockwise") { Task { await load(again: true) } }.disabled(working)
                }
                ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } }
            }
        }
        .tint(Palette.tabActive)
        .task { await load(again: false) }
    }

    private func load(again: Bool) async {
        working = true
        note = nil
        do {
            info = try await MovieLibrary.shared.load(subject.code, film: subject.film, again: again)
            if info == nil { note = "Không nguồn nào có thông tin của mã này." }
        } catch { note = errorText(error).map { "Chưa tra được: " + $0 } }
        working = false
    }

    @ViewBuilder private func content(_ info: MovieInfo) -> some View {
        if let cover = MovieLibrary.shared.covers[info.code] {
            Image(uiImage: cover).resizable().scaledToFit()
                .secret(28)
                .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        VStack(alignment: .leading, spacing: 6) {
            Text(info.name).font(.title3.bold()).textSelection(.enabled)
            if info.name != info.original && !info.original.isEmpty {
                Text(info.original).font(.subheadline).foregroundStyle(Palette.textMuted).textSelection(.enabled)
            }
        }
        .secret()
        Button {
            dismiss()
            Task {
                // Chờ tấm này trượt xuống xong mới mở trình phát.
                try? await Task.sleep(for: .seconds(0.6))
                subject.play()
            }
        } label: {
            Label("Xem phim", systemImage: "play.fill")
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Palette.accentButton, in: RoundedRectangle(cornerRadius: 14))
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        VStack(spacing: 0) {
            row("Ngày ra", info.date)
            row("Thời lượng", info.minutes > 0 ? "\(info.minutes) phút" : "")
            row("Hãng", info.maker)
            row("Loạt phim", info.series)
            row("Đạo diễn", info.director)
            row("Diễn viên", info.actors.joined(separator: ", "))
            row("Thể loại", info.tags.joined(separator: ", "))
            row("Nguồn", info.source)
        }
        .padding(.horizontal, 16)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
        .secret()
        if !info.plot.isEmpty { Text(info.plot).font(.subheadline).secret() }
    }

    @ViewBuilder private func row(_ name: String, _ value: String) -> some View {
        if !value.isEmpty {
            HStack(alignment: .top, spacing: 16) {
                Text(name).foregroundStyle(Palette.textMuted)
                Spacer(minLength: 0)
                Text(value).multilineTextAlignment(.trailing)
            }
            .font(.subheadline)
            .padding(.vertical, 12)
        }
    }
}
