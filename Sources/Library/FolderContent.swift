import Observation
import SwiftUI

enum FolderSort: String, CaseIterable, Identifiable {
    case name = "Theo tên"
    case newest = "Mới nhất trước"

    var id: String { rawValue }
}

/// Tải và giữ danh sách của một thư mục.
@MainActor
@Observable
final class FolderLoader {
    let folder: Folder
    private(set) var files: [LibraryEntry]?
    private(set) var error: String?
    private(set) var loading = false
    /// Link chia sẻ đòi mật khẩu.
    private(set) var needsPass = false
    @ObservationIgnored private var generation = 0

    init(_ folder: Folder) { self.folder = folder }

    #if DEBUG
    init(sample: Folder, files: [LibraryEntry]) {
        folder = sample
        self.files = files
    }
    #endif

    func load(from catalog: Catalog) async {
        generation += 1
        let mine = generation
        loading = true
        error = nil
        needsPass = false
        do {
            let result = try await catalog.list(folder)
            guard mine == generation else { return }
            files = result
        } catch {
            guard mine == generation else { return }
            self.error = errorText(error)
            if case PikPakError.needPassCode = error { needsPass = true }
        }
        loading = false
    }

    func reset() {
        generation += 1
        files = nil
        error = nil
        loading = false
    }
}

/// Danh sách file trong thư mục, dùng cho cả gốc kho và thư mục con.
struct FolderContent: View {
    let title: String
    let loader: FolderLoader
    /// Có khi thư mục nằm trong link chia sẻ.
    var share: ShareActions?

    @Environment(Catalog.self) private var catalog
    @Environment(Playback.self) private var playback
    @Environment(DownloadManager.self) private var downloads
    @State private var removing: LibraryEntry?
    @State private var removeError: String?
    @State private var converting: LibraryEntry?
    @State private var movie: MovieSheet.Subject?
    @AppStorage(Options.looksUp) private var looksUp = true
    @State private var pass = ""
    @AppStorage("pikpak.sort") private var sort = FolderSort.name

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer()
                Menu {
                    Picker("Sắp xếp", selection: $sort) {
                        ForEach(FolderSort.allCases) { Text($0.rawValue).tag($0) }
                    }
                } label: {
                    Text(sort.rawValue)
                        .font(.footnote)
                        .foregroundStyle(Palette.textMuted)
                        .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)

            if let error = loader.error {
                VStack(spacing: 12) {
                    Text(error)
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                    if loader.needsPass, case let .share(id, _) = loader.folder {
                        TextField("", text: $pass, prompt: Text("Mật khẩu của link").foregroundStyle(Palette.textMuted))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.go)
                            .onSubmit { unlock(id) }
                            .modifier(FieldBox())
                        Button("Mở link") { unlock(id) }
                            .font(.body.weight(.semibold))
                            .frame(minHeight: 44)
                            .foregroundStyle(Palette.tabActive)
                    } else {
                    Button("Thử lại") { Task { await loader.load(from: catalog) } }
                        .font(.body.weight(.semibold))
                        .frame(minHeight: 44)
                        .foregroundStyle(Palette.tabActive)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(20)
            }

            if let files = loader.files {
                if files.isEmpty {
                    Text("Thư mục trống")
                        .foregroundStyle(Palette.textMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                } else {
                    rows(sorted(files))
                }
            } else if loader.loading {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.top, 60)
            }
        }
        .confirmationDialog("Xoá “\(removing?.name ?? "")” khỏi iPhone?",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { file in
            Button("Xoá", role: .destructive) { remove(file) }
            Button("Huỷ", role: .cancel) {}
        } message: { file in
            Text(file.isFolder ? "Xoá cả thư mục và mọi phim bên trong, không lấy lại được." : "Xoá hẳn, không lấy lại được.")
        }
        .confirmationDialog("Đổi “\(converting?.name ?? "")” sang MP4?",
                            isPresented: Binding(get: { converting != nil }, set: { if !$0 { converting = nil } }),
                            titleVisibility: .visible, presenting: converting) { file in
            Button("Đổi, xong thì xoá bản .ts") { convert(file, keepsOld: false) }
            Button("Đổi, giữ cả hai bản") { convert(file, keepsOld: true) }
            Button("Huỷ", role: .cancel) {}
        } message: { _ in Text("Không nén lại nên hình và tiếng giữ nguyên. Lúc đổi cần chỗ trống bằng dung lượng phim.") }
        .sheet(item: $movie) { MovieSheet(subject: $0) }
        .alert("Chưa xoá được", isPresented: Binding(get: { removeError != nil }, set: { if !$0 { removeError = nil } })) {
            Button("Đóng", role: .cancel) {}
        } message: { Text(removeError ?? "") }
        .task {
            if loader.files == nil && !loader.loading { await loader.load(from: catalog) }
        }
    }

    private func unlock(_ id: String) {
        let code = pass.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else { return }
        ShareLinks.shared.add(PikPakShare(id: id, passCode: code))
        pass = ""
        Task { await loader.load(from: catalog) }
    }

    private func convert(_ file: LibraryEntry, keepsOld: Bool) {
        TSConverter.shared.convert(file.playItem.fileId, keepsOld: keepsOld) { Task { await loader.load(from: catalog) } }
    }

    private func remove(_ file: LibraryEntry) {
        do {
            try LocalFiles.remove(file.playItem.fileId)
            playback.history.remove(file.playItem.id)
        } catch { removeError = error.localizedDescription }
        Task { await loader.load(from: catalog) }
    }

    private func sorted(_ files: [LibraryEntry]) -> [LibraryEntry] {
        guard sort == .newest else { return files }
        return files.sorted { a, b in
            if a.isFolder != b.isFolder { return a.isFolder }
            return a.modified > b.modified
        }
    }

    private func rows(_ files: [LibraryEntry]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(files) { file in
                Group {
                    if let folder = file.folder {
                        NavigationLink(value: FolderPlace(folder: folder, name: file.name)) { FileRow(file: file) }
                            .buttonStyle(.plain)
                    } else if file.isVideo {
                        Button {
                            playback.play(file.playItem, folder: files)
                        } label: {
                            FileRow(file: file, progress: playback.history.entries[file.playItem.id]?.progress)
                        }
                        .buttonStyle(.plain)
                    } else {
                        FileRow(file: file)
                    }
                }
                .contextMenu {
                    if let share, let link = file.playItem.server {
                        if file.isVideo { Button("Lưu rồi phát", systemImage: "play.square.stack") { share.asking = file } }
                        Button("Lưu vào kho", systemImage: "tray.and.arrow.down") { share.save([file], share: link, catalog.pikpak) }
                    } else if !file.isFolder && (file.playItem.source == .pikPak || file.playItem.source == .nas) {
                        Button("Tải về máy", systemImage: "arrow.down.to.line") { downloads.add(file) }
                    }
                    if file.isVideo, looksUp, let code = MovieCode.find(file.name) {
                        Button("Thông tin phim", systemImage: "info.circle") {
                            movie = MovieSheet.Subject(code: code, film: file.name) { playback.play(file.playItem, folder: files) }
                        }
                    }
                    if file.playItem.source == .local && !file.isFolder && file.name.lowercased().hasSuffix(".ts") {
                        Button("Đổi sang MP4", systemImage: "arrow.triangle.2.circlepath") { converting = file }
                    }
                    if file.playItem.source == .local {
                        Button("Xoá khỏi máy", systemImage: "trash", role: .destructive) { removing = file }
                    }
                }
                if file.id != files.last?.id {
                    Divider().overlay(Palette.border)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
        .padding(.horizontal, 16)
    }
}

/// Màn một thư mục con, hoặc gốc của một NAS.
struct FolderScreen: View {
    let place: FolderPlace

    @Environment(Catalog.self) private var catalog
    @State private var loader: FolderLoader
    @State private var actions = ShareActions()

    init(place: FolderPlace) {
        self.place = place
        _loader = State(initialValue: FolderLoader(place.folder))
    }

    #if DEBUG
    init(sample files: [LibraryEntry], share: String) {
        place = FolderPlace(folder: .share(id: share, parent: ""), name: "Phim cuối tuần")
        _loader = State(initialValue: FolderLoader(sample: place.folder, files: files))
    }
    #endif

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if case let .share(id, parent) = place.folder {
                    SharePanel(share: id, actions: actions, isRoot: parent.isEmpty)
                    FolderContent(title: loader.files.map { "\($0.count) mục" } ?? "Đang mở", loader: loader, share: actions)
                } else {
                    FolderContent(title: loader.files.map { "\($0.count) mục" } ?? "Đang mở", loader: loader)
                }
            }
            .padding(.bottom, 24)
        }
        // Task riêng: danh sách vẽ lại giữa chừng không làm huỷ lần tải.
        .refreshable { await Task { await loader.load(from: catalog) }.value }
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle(place.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.background, for: .navigationBar)
        .toolbar {
            if case let .share(id, _) = place.folder, let files = loader.files, !files.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Lưu hết vào kho", systemImage: "tray.and.arrow.down") { actions.save(files, share: id, catalog.pikpak) }
                        .disabled(actions.busy != nil)
                }
            }
        }
    }
}

struct FileRow: View {
    let file: LibraryEntry
    var progress: Double?
    /// Thư mục chứa, chỉ hiện ở kết quả tìm kiếm.
    var place = ""

    var body: some View {
        HStack(spacing: 14) {
            if let cover {
                Image(uiImage: cover)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 84, height: 58)
                    .secret(12)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                Image(systemName: icon)
                    .font(.system(size: 22))
                    .foregroundStyle(file.isFolder ? Palette.accent2 : file.isVideo ? Palette.accent : Palette.textMuted)
                    .frame(width: 28)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(file.name)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .secret()
                if let title = info?.name {
                    Text(title).font(.footnote).lineLimit(2).foregroundStyle(Palette.accent2).secret()
                }
                Text(place.isEmpty ? file.detail : file.detail + " · " + place)
                    .lineLimit(2)
                    .font(.footnote)
                    .foregroundStyle(Palette.textMuted)
                if let progress {
                    ProgressView(value: progress).tint(Palette.accent)
                }
            }
            Spacer(minLength: 0)

            if file.isFolder {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Palette.textMuted)
            }
        }
        .foregroundStyle(Palette.text)
        .padding(.vertical, 8)
        .frame(minHeight: 64)
        .contentShape(Rectangle())
        .task(id: movies.showsInLists && looksUp) {
            guard let code else { return }
            _ = try? await movies.load(code, film: file.name)
        }
    }

    @AppStorage(Options.looksUp) private var looksUp = true
    private var movies: MovieLibrary { .shared }
    private var code: String? { movies.showsInLists && looksUp && file.isVideo ? MovieCode.find(file.name) : nil }
    private var info: MovieInfo? { code.flatMap { movies.known[$0] } }
    private var cover: UIImage? { code.flatMap { movies.covers[$0] } }

    private var icon: String {
        if file.isFolder { return "folder" }
        if file.isVideo { return "play.rectangle" }
        return file.isSubtitle ? "captions.bubble" : "doc"
    }
}
