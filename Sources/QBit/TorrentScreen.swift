import SwiftUI

/// Danh sách tải của qBittorrent trên NAS.
struct TorrentScreen: View {
    let server: NasServer

    @Environment(NasModel.self) private var nas
    @Environment(Playback.self) private var playback
    @State private var items: [QBittorrent.Item]?
    @State private var error: String?
    @State private var magnet = ""
    @State private var note: String?
    @State private var busy = false
    @State private var removing: QBittorrent.Item?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    TextField("", text: $magnet, prompt: Text("Dán magnet để NAS tải").foregroundStyle(Palette.textMuted))
                        .modifier(FieldBox())
                    Button { add() } label: {
                        Text("Thêm")
                            .font(.body.weight(.semibold))
                            .padding(.horizontal, 18)
                            .frame(minHeight: 52)
                            .background(Palette.accentButton, in: RoundedRectangle(cornerRadius: 14))
                            .foregroundStyle(.white)
                    }
                    .disabled(busy || !magnet.contains(":"))
                }
                if let note { Text(note).font(.subheadline) }
                if let error { Text(error).font(.subheadline).foregroundStyle(Palette.tabActive) }
                if let items {
                    if items.isEmpty { Text("Chưa có gì.").foregroundStyle(Palette.textMuted) }
                    ForEach(items) { item in row(item) }
                } else if error == nil {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.text)
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("qBittorrent · " + server.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.background, for: .navigationBar)
        .task {
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(error == nil ? 3 : 10))
            }
        }
        .confirmationDialog("Xoá “\(removing?.name ?? "")”?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { item in
            Button("Chỉ bỏ khỏi danh sách, giữ phim trên NAS") { act { try await $0.remove(item.id, files: false) } }
            Button("Xoá cả phim trên NAS", role: .destructive) { act { try await $0.remove(item.id, files: true) } }
            Button("Huỷ", role: .cancel) {}
        }
    }

    private func row(_ item: QBittorrent.Item) -> some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 7) {
                Text(item.name).lineLimit(2).truncationMode(.middle).secret()
                ProgressView(value: min(1, max(0, item.progress))).tint(item.isDone ? Palette.accent2 : Palette.accent)
                Text(item.status).font(.footnote.monospacedDigit()).foregroundStyle(Palette.textMuted)
            }
            .padding(.trailing, 6)
            if item.isDone {
                icon("play.fill", "Xem \(item.name)") { play(item) }
            } else if item.isStopped {
                icon("arrow.down.circle", "Tải tiếp \(item.name)") { act { try await $0.start(item.id) } }
            } else {
                icon("pause.fill", "Dừng \(item.name)") { act { try await $0.stop(item.id) } }
            }
            icon("trash", "Xoá \(item.name)") { removing = item }
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.vertical, 14)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
    }

    private func icon(_ name: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .disabled(busy)
        .accessibilityLabel(label)
    }

    private func load() async {
        do {
            items = try await nas.qbittorrent(server).list()
            error = nil
        } catch { if let text = errorText(error) { self.error = text } }
    }

    private func act(_ work: @escaping (QBittorrent) async throws -> Void) {
        busy = true
        Task {
            do { try await work(try nas.qbittorrent(server)) } catch { self.error = errorText(error) }
            busy = false
            await load()
        }
    }

    private func add() {
        let link = magnet.trimmingCharacters(in: .whitespacesAndNewlines)
        note = nil
        act { client in
            try await client.add(link)
            magnet = ""
            note = "Đã gửi về NAS."
        }
    }

    /// Phim đã xong: mở qua thư mục chia sẻ của NAS.
    private func play(_ item: QBittorrent.Item) {
        busy = true
        error = nil
        Task {
            do {
                var file = try await nas.find(item.path, on: server.id)
                if file.isFolder {
                    let films = try await nas.list(server: server.id, path: file.path).filter {
                        !$0.isFolder && PikPakFile.videoExtensions.contains(($0.name as NSString).pathExtension.lowercased())
                    }
                    guard let biggest = films.max(by: { $0.size < $1.size }) else { throw NasError("Trong thư mục này không có phim.") }
                    file = biggest
                }
                playback.play(LibraryEntry(file, server: server.id).playItem)
            } catch { self.error = errorText(error) }
            busy = false
        }
    }
}
