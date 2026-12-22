import Foundation
import Observation

/// Phim và thư mục nằm ngoài app (app Tệp, iCloud, ổ cắm ngoài): phát thẳng file gốc, không chép.
/// iOS chỉ cho nhớ chỗ bằng "bookmark"; file gốc bị xoá hay dời đi thì phải chọn lại.
@MainActor
@Observable
final class LinkedFiles {
    struct Link: Codable, Identifiable, Hashable {
        let id: String
        let name: String
        let isFolder: Bool
        var bookmark: Data
        var added = Date()
    }

    static let shared = LinkedFiles()

    private(set) var links: [Link]
    /// Chỗ đã xin quyền, giữ tới khi tắt app.
    @ObservationIgnored private var opened: [String: URL] = [:]

    private static let key = "local.links"
    private static let limit = 60

    private init() {
        links = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Link].self, from: $0) } ?? []
    }

    /// Nhớ một file hoặc thư mục anh vừa chọn. Trả về `nil` khi nó vốn nằm trong thư mục readerPM.
    func add(_ url: URL) throws -> Link? {
        let root = LocalFiles.root.resolvingSymlinksInPath().path
        if url.resolvingSymlinksInPath().path.hasPrefix(root + "/") { return nil }
        let scoped = url.startAccessingSecurityScopedResource()
        let isFolder = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
        let bookmark: Data
        do { bookmark = try url.bookmarkData() } catch {
            if scoped { url.stopAccessingSecurityScopedResource() }
            throw NasError("iPhone không cho app nhớ chỗ của “\(url.lastPathComponent)”.")
        }
        // Chọn lại đúng file cũ: dùng lại dòng cũ để còn chỗ xem dở.
        if let old = links.first(where: { $0.name == url.lastPathComponent && (try? place($0.id)) == url.standardizedFileURL }) {
            if scoped { url.stopAccessingSecurityScopedResource() }
            return old
        }
        let link = Link(id: UUID().uuidString, name: url.lastPathComponent, isFolder: isFolder, bookmark: bookmark)
        opened[link.id] = url.standardizedFileURL
        links.insert(link, at: 0)
        for old in links.dropFirst(Self.limit) { release(old.id) }
        links = Array(links.prefix(Self.limit))
        save()
        return link
    }

    /// Bỏ khỏi danh sách; file gốc giữ nguyên.
    func remove(_ id: String) {
        release(id)
        links.removeAll { $0.id == id }
        save()
    }

    private func release(_ id: String) { opened.removeValue(forKey: id)?.stopAccessingSecurityScopedResource() }

    /// Nơi đang nằm của file gốc.
    func place(_ id: String) throws -> URL {
        if let url = opened[id] { return url }
        guard let i = links.firstIndex(where: { $0.id == id }) else { throw NasError("Phim này đã bỏ khỏi danh sách.") }
        var old = false
        guard let url = try? URL(resolvingBookmarkData: links[i].bookmark, bookmarkDataIsStale: &old) else {
            throw NasError("Không thấy “\(links[i].name)” nữa. File gốc có thể đã bị xoá hoặc dời đi, anh chọn lại nhé.")
        }
        _ = url.startAccessingSecurityScopedResource()
        if old, let fresh = try? url.bookmarkData() {
            links[i].bookmark = fresh
            save()
        }
        opened[id] = url.standardizedFileURL
        return url.standardizedFileURL
    }

    func file(_ id: String, _ path: String) throws -> URL {
        let base = try place(id)
        return path.isEmpty ? base : base.appending(path: path)
    }

    func item(for link: Link) -> PlayItem {
        PlayItem(source: .linked, server: link.id, fileId: "", folderId: "", name: link.name)
    }

    private func save() { UserDefaults.standard.set(try? JSONEncoder().encode(links), forKey: Self.key) }

    /// File trên iCloud chưa tải về máy thì chờ iOS tải xong.
    nonisolated static func fetchIfNeeded(_ url: URL) async throws {
        let info = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey])
        guard info?.isUbiquitousItem == true, info?.ubiquitousItemDownloadingStatus != .current else {
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw NasError("Không thấy file gốc nữa. Có thể nó đã bị xoá hoặc dời đi.")
            }
            return
        }
        try await Task.detached {
            var problem: NSError?
            NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &problem) { _ in }
            if let problem { throw problem }
        }.value
    }
}
