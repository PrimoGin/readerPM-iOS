import PhotosUI
import SwiftUI

/// Tab "Trên máy" của Thư viện: phim nằm ngoài app (phát thẳng file gốc) và phim trong thư mục readerPM.
struct LocalView: View {
    let loader: FolderLoader
    /// Đổi số thì mở bảng chọn file, cho nút Thêm ở đầu Thư viện.
    var opensFile = 0
    private static var lastOpened = 0

    @Environment(Catalog.self) private var catalog
    @Environment(Playback.self) private var playback
    @Environment(\.scenePhase) private var scenePhase
    @State private var showsPhotos = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var busy = false
    @State private var error: String?

    private var outside: LinkedFiles { .shared }
    private var converter: TSConverter { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button(action: openFile) { action("Mở file", icon: "play.rectangle") }
                Button(action: addFolder) { action("Thêm thư mục", icon: "folder.badge.plus") }
                Menu {
                    Button("Chép từ app Tệp vào readerPM", systemImage: "folder", action: copyFiles)
                    Button("Chép từ app Ảnh vào readerPM", systemImage: "photo") { showsPhotos = true }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .frame(width: 48, height: 48)
                        .background(Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
                        .foregroundStyle(Palette.text)
                }
                .accessibilityLabel("Chép vào readerPM")
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .padding(.horizontal, 16)
            .padding(.top, 18)

            if busy { working("Đang chép vào máy…") }
            if let name = converter.working { working("Đang đổi “\(name)”: \(converter.note ?? "")") }
            if let error {
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(Palette.tabActive)
                    .padding(.horizontal, 20)
                    .padding(.top, 14)
            }

            if !outside.links.isEmpty { links }
            FolderContent(title: "Trong thư mục readerPM", loader: loader)

            Text((AppSignature.opensInPlace ? "“Mở file” và “Thêm thư mục” phát thẳng file gốc, không tốn thêm chỗ." : Self.copyNote) + " Phim tải về nằm trong thư mục readerPM của app Tệp. Bấm ⋯ ở cuối dòng để xem thêm lựa chọn.")
                .font(.footnote)
                .foregroundStyle(Palette.textMuted)
                .padding(.horizontal, 20)
                .padding(.top, 14)
        }
        .onAppear {
            // Vừa đổi sang tab này bằng nút Thêm: màn mới hiện ra nên `onChange` không thấy.
            if opensFile > LocalView.lastOpened { LocalView.lastOpened = opensFile; openFile() }
        }
        .onChange(of: opensFile) { if opensFile > LocalView.lastOpened { LocalView.lastOpened = opensFile; openFile() } }
        .photosPicker(isPresented: $showsPhotos, selection: $photos, matching: .videos, preferredItemEncoding: .current)
        .onChange(of: photos) {
            guard !photos.isEmpty else { return }
            let chosen = photos
            photos = []
            copy {
                for item in chosen { _ = try await item.loadTransferable(type: PickedVideo.self) }
            }
        }
        .onChange(of: scenePhase) {
            // Có thể anh vừa chép phim vào bằng app Tệp.
            if scenePhase == .active && !busy { Task { await loader.load(from: catalog) } }
        }
    }

    private var links: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Ở chỗ khác trên iPhone").font(.headline).padding(.horizontal, 20).padding(.vertical, 12)
            VStack(spacing: 0) {
                ForEach(outside.links) { link in
                    Group {
                        if link.isFolder {
                            NavigationLink(value: FolderPlace(folder: .linked(id: link.id, path: ""), name: link.name)) { row(link) }
                        } else {
                            Button { playback.play(outside.item(for: link), folder: []) } label: { row(link) }
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Bỏ khỏi danh sách, giữ file gốc", systemImage: "minus.circle") {
                            playback.history.remove(outside.item(for: link).id)
                            outside.remove(link.id)
                        }
                    }
                    if link.id != outside.links.last?.id { Divider().overlay(Palette.border) }
                }
            }
            .padding(.horizontal, 16)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
            .padding(.horizontal, 16)
        }
        .padding(.top, 8)
    }

    private func row(_ link: LinkedFiles.Link) -> some View {
        HStack(spacing: 14) {
            Image(systemName: link.isFolder ? "folder.fill" : "play.rectangle.fill")
                .font(.system(size: 22))
                .foregroundStyle(link.isFolder ? Palette.accent2 : Palette.accent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(link.name).lineLimit(2).truncationMode(.middle).secret()
                if let entry = playback.history.entries[outside.item(for: link).id] {
                    ProgressView(value: entry.progress).tint(Palette.accent)
                }
            }
            Spacer(minLength: 0)
            if link.isFolder { Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.textMuted) }
        }
        .foregroundStyle(Palette.text)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
    }

    private func working(_ text: String) -> some View {
        HStack(spacing: 10) {
            ProgressView()
            Text(text).font(.subheadline).foregroundStyle(Palette.textMuted)
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
    }

    private static var copyNote: String {
        "Bản cài này ký bằng mã không trùng với mã app" + (AppSignature.signedId.map { " (\($0))" } ?? "") + " nên iPhone không cho mở thẳng file gốc: “Mở file” sẽ chép phim vào thư mục readerPM rồi phát. Muốn khỏi tốn hai chỗ thì vào app Tệp, giữ tay vào phim, chọn Di chuyển, đưa vào thư mục readerPM."
    }

    private func openFile() {
        error = nil
        Task {
            let files = await FilePicker.pick(many: true, copies: !AppSignature.opensInPlace)
            guard !files.isEmpty else { return }
            if AppSignature.opensInPlace { return open(files) }
            do {
                let taken = try files.map(LocalFiles.takeIn)
                await loader.load(from: catalog)
                if taken.count == 1, let one = taken.first {
                    try? await Task.sleep(for: .seconds(0.6)) // chờ bảng chọn file đóng hẳn
                    playback.play(LocalFiles.item(one), folder: loader.files ?? [])
                }
            } catch { self.error = "Chưa chép được: " + (errorText(error) ?? "bị ngắt") }
        }
    }

    private func addFolder() {
        guard AppSignature.opensInPlace else {
            return error = "Bản cài này không thêm thư mục ngoài app được. Anh vào app Tệp, giữ tay vào thư mục phim, chọn Di chuyển, đưa vào thư mục readerPM: app thấy ngay, không tốn thêm chỗ."
        }
        error = nil
        Task {
            let files = await FilePicker.pick([.folder], copies: false)
            if !files.isEmpty { open(files) }
        }
    }

    private func copyFiles() {
        error = nil
        Task {
            let files = await FilePicker.pick(many: true)
            guard !files.isEmpty else { return }
            do { for file in files { _ = try LocalFiles.takeIn(file) } } catch { self.error = "Chưa chép được: " + (errorText(error) ?? "bị ngắt") }
            await loader.load(from: catalog)
        }
    }

    /// Nhớ chỗ của file gốc; chọn đúng một phim thì phát luôn.
    private func open(_ files: [URL]) {
        do {
            var added: [LinkedFiles.Link] = []
            for file in files { if let link = try outside.add(file) { added.append(link) } }
            var film: PlayItem?
            if added.isEmpty {
                // Vốn nằm sẵn trong thư mục readerPM: một phim thì phát luôn.
                if files.count == 1, let one = files.first, PikPakFile.videoExtensions.contains(one.pathExtension.lowercased()) { film = LocalFiles.item(one) } else {
                    error = "File này đã nằm trong thư mục readerPM, có sẵn ở danh sách dưới."
                }
            } else if added.count == 1, let one = added.first, !one.isFolder { film = outside.item(for: one) }
            if let film {
                Task {
                    try? await Task.sleep(for: .seconds(0.6)) // chờ bảng chọn file đóng hẳn
                    playback.play(film, folder: [])
                }
            }
        } catch { self.error = errorText(error) }
    }

    private func copy(_ work: @escaping @MainActor () async throws -> Void) {
        busy = true
        error = nil
        Task {
            do { try await work() } catch { self.error = "Chưa chép được: \(error.localizedDescription)" }
            busy = false
            await loader.load(from: catalog)
        }
    }

    private func action(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(Palette.text)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
    }
}
