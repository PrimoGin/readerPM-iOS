import Foundation
import Observation

/// Một thư mục ở bất cứ nguồn nào.
enum Folder: Hashable {
    case pikPak(id: String)
    /// Bên trong một link chia sẻ PikPak, chưa lưu vào kho; `parent` rỗng là lớp ngoài cùng.
    case share(id: String, parent: String)
    case nas(server: String, path: String)
    case local(path: String)
    /// Thư mục ngoài app, `id` là mã trong `LinkedFiles`.
    case linked(id: String, path: String)
}

/// Thư mục kèm tên, dùng để chuyển màn.
struct FolderPlace: Hashable {
    let folder: Folder
    let name: String
}

/// Một dòng trong danh sách, không phụ thuộc nguồn.
struct LibraryEntry: Identifiable, Hashable {
    let id: String
    let name: String
    let detail: String
    /// Có giá trị khi là thư mục.
    let folder: Folder?
    let isVideo: Bool
    let isSubtitle: Bool
    let size: Int64
    /// Chỉ so sánh được trong cùng một thư mục.
    let modified: String
    let playItem: PlayItem
    /// Link ảnh xem trước, chỉ PikPak có.
    var thumbnail = ""

    var isFolder: Bool { folder != nil }

    init(_ f: PikPakFile) {
        id = f.id
        name = f.name
        detail = f.detail
        folder = f.isFolder ? .pikPak(id: f.id) : nil
        isVideo = !f.isFolder && f.isVideo
        isSubtitle = !f.isFolder && f.isSubtitle
        size = f.size
        modified = f.modified
        playItem = PlayItem(source: .pikPak, fileId: f.id, folderId: f.parentId, name: f.name)
        thumbnail = f.isFolder ? "" : f.thumbnail
    }

    /// Mục trong link chia sẻ của người khác.
    init(_ f: PikPakFile, share: String, parent: String) {
        let base = LibraryEntry(f)
        self.init(id: base.id, name: base.name, detail: base.detail, folder: f.isFolder ? .share(id: share, parent: f.id) : nil, isVideo: base.isVideo,
                  isSubtitle: base.isSubtitle, size: base.size, modified: base.modified,
                  playItem: PlayItem(source: .pikPak, server: share, fileId: f.id, folderId: parent, name: f.name))
        thumbnail = base.thumbnail
    }

    /// Phim, file, ảnh trong một tin Telegram.
    init(_ m: TelegramMedia) {
        let ext = (m.name as NSString).pathExtension.lowercased()
        self.init(id: m.id, name: m.name, detail: m.detail, folder: nil, isVideo: m.kind == .video,
                  isSubtitle: PikPakFile.subtitleExtensions.contains(ext), size: m.size, modified: String(format: "%014.0f", m.date),
                  playItem: PlayItem(source: .telegram, fileId: m.id, folderId: "\(m.chatId)", name: m.name))
    }

    /// Mục trong một thư mục ngoài app.
    init(_ f: NasFile, link: String) {
        var base = LibraryEntry(f, server: nil)
        base = LibraryEntry(
            id: link + "/" + f.path, name: base.name, detail: base.detail,
            folder: f.isFolder ? .linked(id: link, path: f.path) : nil, isVideo: base.isVideo, isSubtitle: base.isSubtitle,
            size: base.size, modified: base.modified,
            playItem: PlayItem(source: .linked, server: link, fileId: f.path, folderId: NasPath.parent(f.path), name: f.name))
        self = base
    }

    private init(id: String, name: String, detail: String, folder: Folder?, isVideo: Bool, isSubtitle: Bool,
                 size: Int64, modified: String, playItem: PlayItem) {
        self.id = id
        self.name = name
        self.detail = detail
        self.folder = folder
        self.isVideo = isVideo
        self.isSubtitle = isSubtitle
        self.size = size
        self.modified = modified
        self.playItem = playItem
    }

    /// `server` là `nil` với phim trên máy.
    init(_ f: NasFile, server: String?) {
        let ext = (f.name as NSString).pathExtension.lowercased()
        id = f.path
        name = f.name
        detail = f.isFolder ? "Thư mục" : f.size > 0 ? PikPakFile.sizeText(f.size) : ext.uppercased()
        if !f.isFolder {
            folder = nil
        } else if let server {
            folder = .nas(server: server, path: f.path)
        } else {
            folder = .local(path: f.path)
        }
        isVideo = !f.isFolder && PikPakFile.videoExtensions.contains(ext)
        isSubtitle = !f.isFolder && PikPakFile.subtitleExtensions.contains(ext)
        size = f.size
        modified = f.modified.map { String(format: "%014.0f", $0.timeIntervalSince1970) } ?? ""
        playItem = PlayItem(source: server == nil ? .local : .nas, server: server, fileId: f.path, folderId: NasPath.parent(f.path), name: f.name)
    }
}

/// Link cho VLC, kèm tuỳ chọn riêng của nguồn (tên đăng nhập NAS...). Không ghi ra log.
struct PlayLink: Equatable, Sendable {
    let url: URL
    var options: [String] = []
}

/// Cổng chung tới mọi nguồn: liệt kê thư mục, lấy link phát, tìm các tập cùng thư mục.
@MainActor
@Observable
final class Catalog {
    let pikpak: PikPakModel
    let nas: NasModel
    /// File PikPak vừa hỏi cho trình phát, để máy nghe khỏi hỏi lại.
    @ObservationIgnored private var asked: (key: PlayItem.ID, file: PikPakFile, at: Date, used: Date)?

    init(pikpak: PikPakModel, nas: NasModel) {
        self.pikpak = pikpak
        self.nas = nas
    }

    /// Thư mục trước, rồi theo tên, "Tập 2" trước "Tập 10".
    func list(_ folder: Folder) async throws -> [LibraryEntry] {
        let entries: [LibraryEntry]
        switch folder {
        case let .pikPak(id):
            entries = try await pikpak.list(folder: id).map { LibraryEntry($0) }
        case let .share(id, parent):
            entries = try await pikpak.list(share: id, parent: parent).map { LibraryEntry($0, share: id, parent: parent) }
        case let .nas(server, path):
            entries = try await nas.list(server: server, path: path).map { LibraryEntry($0, server: server) }
        case let .local(path):
            entries = try await LocalFiles.list(path).map { LibraryEntry($0, server: nil) }
        case let .linked(id, path):
            entries = try await LocalFiles.list(path, in: LinkedFiles.shared.place(id)).map { LibraryEntry($0, link: id) }
        }
        return entries.sorted { a, b in
            if a.isFolder != b.isFolder { return a.isFolder }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    /// Mọi mục cùng thư mục với phim: các tập khác và file phụ đề.
    func neighbours(of item: PlayItem) async throws -> [LibraryEntry] {
        let folder: Folder
        switch item.source {
        case .pikPak: folder = item.server.map { .share(id: $0, parent: item.folderId) } ?? .pikPak(id: item.folderId)
        case .nas: folder = .nas(server: item.server ?? "", path: item.folderId)
        case .local: folder = .local(path: item.folderId)
        case .web, .telegram: return []
        case .linked:
            // Mở một file lẻ thì iOS không cho xem các file nằm cạnh nó.
            guard !item.fileId.isEmpty else { return [] }
            folder = .linked(id: item.server ?? "", path: item.folderId)
        }
        return try await list(folder)
    }

    /// Tải trọn một file nhỏ (phụ đề).
    func data(of entry: LibraryEntry, limit: Int) async throws -> Data {
        guard entry.size <= Int64(limit) else { throw NasError("file quá lớn") }
        let item = entry.playItem
        switch item.source {
        case .web:
            throw NasError("Phim trên web không có phụ đề cùng thư mục.")
        case .telegram:
            return try await TelegramModel.shared.read(item.fileId)
        case .local:
            return try Data(contentsOf: LocalFiles.url(item.fileId))
        case .linked:
            let url = try LinkedFiles.shared.file(item.server ?? "", item.fileId)
            try await LinkedFiles.fetchIfNeeded(url)
            return try Data(contentsOf: url)
        case .nas:
            return try await nas.read(server: item.server ?? "", path: item.fileId, limit: limit)
        case .pikPak:
            let link = try await pikpak.file(for: item).originalLink
            guard let url = URL(string: link), !link.isEmpty else { throw PikPakError.message("PikPak không trả link") }
            var request = URLRequest(url: url, timeoutInterval: 30)
            request.setValue(PikPakAPI.userAgent, forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) else { throw PikPakError.message("PikPak trả lỗi \(status)") }
            return data
        }
    }

    /// Trình phát vừa hỏi file này thì dùng lại, khỏi chờ PikPak thêm lần nữa. Xin lại trong vòng 30 giây là link có thể hỏng: hỏi mới.
    private func recentFile(_ item: PlayItem) async throws -> PikPakFile {
        if let had = asked, had.key == item.id, Date().timeIntervalSince(had.at) < 600, Date().timeIntervalSince(had.used) > 30 {
            asked?.used = Date()
            return had.file
        }
        let file = try await pikpak.file(for: item)
        asked = (item.id, file, Date(), Date())
        return file
    }

    /// Nơi máy nghe lấy tiếng phim. `playing` là link trình phát đang dùng; `track` có khi anh tự chọn rãnh tiếng.
    func sound(for item: PlayItem, playing: PlayLink, track: Int32?, original: Bool = false) async throws -> HeardFilm.Sound {
        switch item.source {
        case .local, .linked:
            return HeardFilm.Sound(link: playing, isLocal: true)
        case .web:
            if item.isHLS == true && Options.hearsWebAhead { await HLSProxy.shared.readsAhead() }
            return HeardFilm.Sound(link: playing, isHLS: item.isHLS == true, isWeb: true)
        case .telegram:
            // Đã tải xong thì đọc thẳng file; đang tải thì đọc theo hình, không giành chỗ.
            let link = try await TelegramModel.shared.playLink(item.fileId, quiet: true)
            return HeardFilm.Sound(link: link, isLocal: link.url.isFileURL, isSlow: !link.url.isFileURL)
        case .nas:
            let link = try await nas.link(server: item.server ?? "", path: item.fileId)
            var sound = HeardFilm.Sound(link: link)
            if case let .smb(account, path) = try await nas.source(server: item.server ?? "", path: item.fileId) {
                let reader = SMBReader(account, path)
                sound.read = { try await reader.read($0) }
            }
            return sound
        case .pikPak:
            // Bản nhỏ PikPak đổi sẵn chỉ có một rãnh tiếng; đã chọn rãnh khác thì phải đọc bản gốc.
            let file = try await recentFile(item)
            let text = track == nil && !original && !file.smallLink.isEmpty ? file.smallLink : file.originalLink
            guard let url = URL(string: text), !text.isEmpty else { throw PikPakError.message("PikPak không trả link cho phim này.") }
            PikPakTrace.shared.film(text == file.originalLink ? "bản gốc" : "bản nhỏ PikPak đổi sẵn")
            return HeardFilm.Sound(link: PlayLink(url: url, options: [":http-user-agent=" + PikPakAPI.userAgent]))
        }
    }

    func links(for item: PlayItem) async throws -> [PlayLink] {
        switch item.source {
        case .web:
            guard let url = URL(string: item.fileId) else { throw NasError("Link phim không hợp lệ.") }
            var options: [String] = []
            if let agent = item.headers?["User-Agent"] { options.append(":http-user-agent=" + agent) }
            if let page = item.headers?["Referer"] { options.append(":http-referrer=" + page) }
            if let audio = item.audio, !audio.isEmpty { options.append(":input-slave=" + audio) }
            let direct = PlayLink(url: url, options: options)
            // Đi qua máy chủ trong máy trước; không được thì VLC mở thẳng link gốc.
            if item.isHLS == true, let clean = try? await HLSProxy.shared.open(url, headers: item.headers ?? [:]) {
                return [PlayLink(url: clean), direct]
            }
            return [direct]
        case .telegram:
            return [try await TelegramModel.shared.playLink(item.fileId)]
        case .local:
            let url = LocalFiles.url(item.fileId)
            guard FileManager.default.fileExists(atPath: url.path) else { throw NasError("Phim này không còn trên máy.") }
            let sound = LocalFiles.soundFile(for: url)
            let hasSound = FileManager.default.fileExists(atPath: sound.path)
            return [PlayLink(url: url, options: hasSound ? [":input-slave=" + sound.absoluteString] : [])]
        case .linked:
            let url = try LinkedFiles.shared.file(item.server ?? "", item.fileId)
            try await LinkedFiles.fetchIfNeeded(url)
            return [PlayLink(url: url)]
        case .nas:
            return [try await nas.link(server: item.server ?? "", path: item.fileId)]
        case .pikPak:
            let file = try await pikpak.file(for: item)
            asked = (item.id, file, Date(), .distantPast)
            var links: [PlayLink] = []
            for text in [file.originalLink, file.mediaLink] where !text.isEmpty {
                guard let url = URL(string: text) else { continue }
                let link = PlayLink(url: url, options: [":http-user-agent=" + PikPakAPI.userAgent])
                if !links.contains(link) { links.append(link) }
            }
            if links.isEmpty { throw PikPakError.message("PikPak không trả link cho phim này.") }
            return links
        }
    }
}
