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
    @AppStorage("library.grid") private var isGrid = false
    @AppStorage("library.groups") private var groupsVersions = true
    @State private var viewing: FileViewer.Subject?
    @State private var choosing: FilmGroup?
    @State private var cannotOpen = false
    /// Dòng vừa bấm ⋯.
    @State private var asked: LibraryEntry?
    @Namespace private var space

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer()
                Menu {
                    Picker("Sắp xếp", selection: $sort) {
                        ForEach(FolderSort.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Toggle("Lưới ảnh bìa", systemImage: "square.grid.2x2", isOn: $isGrid)
                    Toggle("Gom các bản cùng mã", systemImage: "square.stack", isOn: $groupsVersions)
                    if looksUp {
                        Button("Lấy thông tin phim cả thư mục", systemImage: "text.magnifyingglass") { MovieBatch.shared.start(loader.folder, catalog) }
                            .disabled(MovieBatch.shared.isRunning)
                    }
                } label: {
                    Label(sort.rawValue, systemImage: isGrid ? "square.grid.2x2" : "list.bullet")
                        .font(.footnote)
                        .foregroundStyle(Palette.textMuted)
                        .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)

            batchNote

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
        .asksToDelete($removing, title: { Privacy.shared.isOn ? "Xoá mục này khỏi iPhone?" : "Xoá “\($0.name)” khỏi iPhone?" },
                      message: { ($0.isFolder ? "Xoá cả thư mục và mọi phim bên trong. " : "") + "Xoá xong có nút Hoàn tác trong vài giây, sau đó là mất hẳn." },
                      action: remove)
        .sheet(item: $asked) { file in
            ActionSheet(title: file.name, note: file.detail) { menu(file, loader.files ?? []) }
        }
        .asksFirst("Đổi “\(converting?.name ?? "")” sang MP4?",
                            isPresented: Binding(get: { converting != nil }, set: { if !$0 { converting = nil } }),
                            titleVisibility: .visible, presenting: converting) { file in
            Button("Đổi, xong thì xoá bản .ts") { convert(file, keepsOld: false) }
            Button("Đổi, giữ cả hai bản") { convert(file, keepsOld: true) }
            Button("Huỷ", role: .cancel) {}
        } message: { _ in Text("Không nén lại nên hình và tiếng giữ nguyên. Lúc đổi cần chỗ trống bằng dung lượng phim.") }
        .sheet(item: $movie) { MovieSheet(subject: $0) }
        .fullScreenCover(item: $viewing) { FileViewer(subject: $0, space: space) }
        .asksFirst(choosing?.code ?? "", isPresented: Binding(get: { choosing != nil }, set: { if !$0 { choosing = nil } }),
                            titleVisibility: .visible, presenting: choosing) { group in
            ForEach(group.versions) { one in
                Button((Privacy.shared.isOn ? "" : one.name + " · ") + one.detail) { playback.play(one.playItem, folder: loader.files) }
            }
            Button("Huỷ", role: .cancel) {}
        } message: { Text("Có \($0.versions.count) bản, anh xem bản nào?") }
        .alert("App chưa mở được loại file này", isPresented: $cannotOpen) {
            Button("Đóng", role: .cancel) {}
        } message: { Text("Anh bấm ⋯ ở file đó rồi chọn Tải về máy, sau đó mở bằng app khác trong app Tệp.") }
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
            let gone = try LocalFiles.setAside(file.playItem.fileId), history = playback.history.entries[file.playItem.id]
            playback.history.remove(file.playItem.id)
            let relist = MyFilms.shared.dropMissing()
            Toasts.shared.show(Privacy.shared.isOn ? "Đã xoá" : "Đã xoá \(file.name)", undone: "Đã lấy lại", keep: gone.erase, undo: {
                do {
                    try gone.restore()
                    relist()
                    if let history { playback.history.bring(back: history) }
                } catch { removeError = "Chưa lấy lại được: \(error.localizedDescription)" }
                Task { await loader.load(from: catalog) }
            })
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

    @ViewBuilder private func rows(_ files: [LibraryEntry]) -> some View {
        let groups = FilmGroup.make(files, groups: groupsVersions)
        if isGrid {
            let films = groups.filter(\.main.isVideo), others = groups.filter { !$0.main.isVideo }
            if !others.isEmpty { list(others, files).padding(.bottom, films.isEmpty ? 0 : 16) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)], spacing: 18) {
                ForEach(films) { group in
                    Button { open(group, files) } label: { FilmCard(group: group, progress: playback.history.entries[group.main.playItem.id]?.progress) }
                        .buttonStyle(.plain)
                        .contextMenu { menu(group.main, files) }
                }
            }
            .padding(.horizontal, 16)
        } else {
            list(groups, files)
        }
    }

    private func list(_ groups: [FilmGroup], _ files: [LibraryEntry]) -> some View {
        LazyVStack(spacing: 8) {
            ForEach(Array(groups.enumerated()), id: \.element.id) { i, group in
                let file = group.main, asks = hasMenu(file)
                SlideIn(index: i + 2) {
                    HStack(spacing: 0) {
                        Group {
                            if let folder = file.folder {
                                NavigationLink(value: FolderPlace(folder: folder, name: file.name)) { FileRow(file: file, hasMore: asks) }
                            } else if file.isVideo {
                                Button { open(group, files) } label: {
                                    FileRow(file: file, progress: playback.history.entries[file.playItem.id]?.progress, versions: group.versions.count)
                                }
                            } else {
                                Button { look(file, files) } label: { FileRow(file: file) }.growSource(file.id, in: space)
                            }
                        }
                        .buttonStyle(PressIn(scale: 0.985))
                        if asks {
                            Button { asked = file } label: {
                                Image(systemName: "ellipsis").font(.system(size: 17, weight: .bold)).foregroundStyle(Palette.textMuted)
                                    .frame(width: 44, height: 56).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Việc khác")
                            .accessibilityValue(Privacy.shared.isOn ? "" : file.name)
                        }
                    }
                    .padding(.leading, 14)
                    .padding(.trailing, asks ? 4 : 14)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .contextMenu { menu(file, files) }
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private func open(_ group: FilmGroup, _ files: [LibraryEntry]) {
        if group.versions.count > 1 { choosing = group } else { playback.play(group.main.playItem, folder: files) }
    }

    private func look(_ file: LibraryEntry, _ files: [LibraryEntry]) {
        viewing = FileViewer.subject(file, in: files)
        if viewing == nil { cannotOpen = true }
    }

    /// Dòng có gì để làm trong `menu` thì mới hiện nút ⋯.
    private func hasMenu(_ file: LibraryEntry) -> Bool {
        file.isVideo || file.playItem.source == .local || (share != nil && file.playItem.server != nil)
            || (!file.isFolder && (file.playItem.source == .pikPak || file.playItem.source == .nas))
    }

    @ViewBuilder private func menu(_ file: LibraryEntry, _ files: [LibraryEntry]) -> some View {
        if file.isVideo {
            let films = MyFilms.shared, item = file.playItem
            Button(films.isListed(item) ? "Bỏ khỏi Danh sách của tôi" : "Thêm vào Danh sách của tôi",
                   systemImage: films.isListed(item) ? "bookmark.slash" : "bookmark") {
                films.toggleList(item)
                Toasts.shared.show(films.isListed(item) ? "Đã thêm vào Danh sách của tôi" : "Đã bỏ khỏi Danh sách của tôi", undo: { films.toggleList(item) })
            }
            Button(films.hasSeen(item) ? "Bỏ đánh dấu đã xem" : "Đánh dấu đã xem", systemImage: "checkmark.circle") {
                let now = !films.hasSeen(item)
                films.setSeen(item, now)
                Toasts.shared.show(now ? "Đã đánh dấu đã xem" : "Đã bỏ dấu đã xem", undo: { films.setSeen(item, !now) })
            }
        }
        if let share, let link = file.playItem.server {
            if file.isVideo { Button("Lưu rồi phát", systemImage: "play.square.stack") { share.asking = file } }
            Button("Lưu vào kho", systemImage: "tray.and.arrow.down") { share.save([file], share: link, catalog.pikpak) }
        } else if !file.isFolder && (file.playItem.source == .pikPak || file.playItem.source == .nas) {
            Button("Tải về máy", systemImage: "arrow.down.to.line") {
                downloads.add(file)
                Toasts.shared.show("Đã thêm vào Tải về")
            }
        }
        if file.isVideo, looksUp, let code = MovieCode.known(file.name) {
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

    /// Đang tra thông tin cả thư mục.
    @ViewBuilder private var batchNote: some View {
        let batch = MovieBatch.shared
        if batch.isRunning || batch.note != nil {
            HStack(spacing: 12) {
                if batch.isRunning { ProgressView() }
                Text(batch.note ?? (batch.done == 0 && batch.total < 1 ? "Đang đọc thư mục: \(batch.folders)" : "Đang tra thông tin phim \(batch.done)/\(batch.total)"))
                    .font(.footnote)
                Spacer()
                Button(batch.isRunning ? "Dừng" : "Đóng") { if batch.isRunning { batch.stop() } else { batch.note = nil } }
                    .foregroundStyle(Palette.tabActive)
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, 16)
            .background(Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
        }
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
        TopScroll {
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
    /// Số bản cùng mã đang gom chung một dòng.
    var versions = 1
    /// Thư mục chứa, chỉ hiện ở kết quả tìm kiếm.
    var place = ""
    /// Cuối dòng đã có nút ⋯ thì thôi mũi tên.
    var hasMore = false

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
                FileIcon(name: icon, isFolder: file.isFolder, isVideo: file.isVideo)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(file.name)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .secret()
                if let title = info?.name {
                    Text(title).font(.footnote).lineLimit(2).foregroundStyle(Palette.accent2).secret()
                }
                Text([versions > 1 ? "\(versions) bản" : "", file.detail, place].filter { !$0.isEmpty }.joined(separator: " · "))
                    .lineLimit(2)
                    .font(.footnote)
                    .foregroundStyle(Palette.textMuted)
                if let progress {
                    ProgressView(value: progress).tint(Palette.accent)
                }
            }
            Spacer(minLength: 0)

            if file.isVideo && MyFilms.shared.hasSeen(file.playItem) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.accent2).accessibilityLabel("Đã xem")
            }
            if file.isFolder && !hasMore {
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
    private var code: String? { movies.showsInLists && looksUp && file.isVideo ? MovieCode.known(file.name) : nil }
    private var info: MovieInfo? { code.flatMap { movies.known[$0] } }
    private var cover: UIImage? { code.flatMap { movies.covers[$0] } }

    private var icon: String {
        if file.isFolder { return "folder.fill" }
        if file.isVideo { return "play.rectangle.fill" }
        if file.isSubtitle { return "captions.bubble" }
        switch FileViewer.kind(of: file.name) {
        case .picture: return "photo"
        case .text: return "doc.text"
        case .document: return "doc.richtext"
        case nil: return "doc"
        }
    }
}

/// Biểu tượng đầu dòng: thư mục màu vàng kem, phim nền san hô với tam giác màu mực.
struct FileIcon: View {
    let name: String
    var isFolder = false
    var isVideo = false

    var body: some View {
        Group {
            if isVideo {
                Image(systemName: name).symbolRenderingMode(.palette).foregroundStyle(Palette.onAccent, Palette.accent)
            } else {
                Image(systemName: name).foregroundStyle(isFolder ? Palette.accent2 : Palette.textMuted)
            }
        }
        .font(.system(size: 22))
        .frame(width: 30)
        .accessibilityHidden(true)
    }
}
