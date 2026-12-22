import PhotosUI
import SwiftUI

/// Tab "Trên máy" của Thư viện: phim nằm ngoài app (phát thẳng file gốc) và phim trong thư mục readerPM.
struct LocalView: View {
    private enum Picking { case file, folder, copy }

    let loader: FolderLoader

    @Environment(Catalog.self) private var catalog
    @Environment(Playback.self) private var playback
    @Environment(\.scenePhase) private var scenePhase
    @State private var picking = Picking.file
    @State private var showsPicker = false
    @State private var showsPhotos = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var busy = false
    @State private var error: String?

    private var outside: LinkedFiles { .shared }
    private var converter: TSConverter { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button { pick(.file) } label: { action("Mở file", icon: "play.rectangle") }
                Button { pick(.folder) } label: { action("Thêm thư mục", icon: "folder.badge.plus") }
                Menu {
                    Button("Chép từ app Tệp vào readerPM", systemImage: "folder") { pick(.copy) }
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

            Text("“Mở file” và “Thêm thư mục” phát thẳng file gốc, không tốn thêm chỗ. Phim tải về nằm trong thư mục readerPM của app Tệp. Giữ tay vào phim để xem thêm lựa chọn.")
                .font(.footnote)
                .foregroundStyle(Palette.textMuted)
                .padding(.horizontal, 20)
                .padding(.top, 14)
        }
        .fileImporter(isPresented: $showsPicker, allowedContentTypes: picking == .folder ? [.folder] : [.item],
                      allowsMultipleSelection: picking != .folder) { result in
            switch result {
            case let .success(files):
                if picking == .copy { copy { try await LocalFiles.bringIn(files) } } else { open(files) }
            case let .failure(problem): error = problem.localizedDescription
            }
        }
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
            Image(systemName: link.isFolder ? "folder" : "play.rectangle")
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

    private func pick(_ what: Picking) {
        picking = what
        error = nil
        showsPicker = true
    }

    /// Nhớ chỗ của file gốc; chọn đúng một phim thì phát luôn.
    private func open(_ files: [URL]) {
        do {
            var added: [LinkedFiles.Link] = []
            for file in files { if let link = try outside.add(file) { added.append(link) } }
            if added.isEmpty { error = "File này đã nằm trong thư mục readerPM, có sẵn ở danh sách dưới." }
            if added.count == 1, let one = added.first, !one.isFolder {
                Task {
                    try? await Task.sleep(for: .seconds(0.6)) // chờ bảng chọn file đóng hẳn
                    playback.play(outside.item(for: one), folder: [])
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
