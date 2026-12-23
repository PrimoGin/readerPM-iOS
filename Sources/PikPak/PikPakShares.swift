import Foundation
import Observation

/// Các link chia sẻ đã mở, kèm mật khẩu; và các bản "Lưu rồi phát" còn nằm trong kho. Chuyển từ `Prefs.shareLinks`, `Prefs.tempCopies`.
@MainActor
@Observable
final class ShareLinks {
    static let shared = ShareLinks()

    struct Link: Codable, Identifiable, Hashable {
        let id: String
        var pass = ""
        var title = ""
        /// Tên do app đặt theo phim bên trong; anh đổi tên rồi thì app không đổi nữa.
        var isAuto = true

        var name: String { title.isEmpty ? "Link " + id : title }
        var address: String { "https://mypikpak.com/s/" + id }
    }

    /// Bản chép app tự lưu vào kho để xem trọn phim; chỉ những bản này app mới hỏi xoá.
    struct Copy: Codable, Identifiable, Hashable {
        let id: String
        let name: String
        let size: Int64
    }

    private(set) var links: [Link] = ShareLinks.read("pikpak.shares")
    private(set) var copies: [Copy] = ShareLinks.read("pikpak.copies")

    func share(_ id: String) -> PikPakShare { PikPakShare(id: id, passCode: links.first { $0.id == id }?.pass ?? "") }

    /// Thêm link mới lên đầu; link cũ thì chỉ cập nhật mật khẩu.
    func add(_ share: PikPakShare) {
        if let i = links.firstIndex(where: { $0.id == share.id }) {
            if !share.passCode.isEmpty { links[i].pass = share.passCode }
        } else {
            links.insert(Link(id: share.id, pass: share.passCode), at: 0)
        }
        save()
    }

    /// Tên theo thứ nằm trong link.
    func name(_ id: String, after files: [PikPakFile]) {
        guard let i = links.firstIndex(where: { $0.id == id }), links[i].isAuto, let first = files.first else { return }
        let title = files.count == 1 ? first.name : "\(first.name) và \(files.count - 1) mục khác"
        guard links[i].title != title else { return }
        links[i].title = title
        save()
    }

    func rename(_ id: String, to title: String) {
        guard let i = links.firstIndex(where: { $0.id == id }) else { return }
        links[i].title = title
        links[i].isAuto = title.isEmpty
        save()
    }

    func remove(_ id: String) {
        links.removeAll { $0.id == id }
        save()
    }

    func add(_ copy: Copy) {
        copies.removeAll { $0.id == copy.id }
        copies.insert(copy, at: 0)
        save()
    }

    func removeCopies(_ ids: [String]) {
        copies.removeAll { ids.contains($0.id) }
        save()
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(links), forKey: "pikpak.shares")
        UserDefaults.standard.set(try? JSONEncoder().encode(copies), forKey: "pikpak.copies")
    }

    private static func read<T: Decodable>(_ key: String) -> [T] {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([T].self, from: $0) } ?? []
    }
}

extension PikPakModel {
    /// Mở một link chia sẻ ở tab Thư viện, như bản Android.
    func openShare(_ share: PikPakShare) {
        ShareLinks.shared.add(share)
        shareToOpen = share.id
    }

    func list(share id: String, parent: String) async throws -> [PikPakFile] {
        let share = ShareLinks.shared.share(id)
        let files = try await run { try await $0.list(share, parent: parent) }
        if parent.isEmpty { ShareLinks.shared.name(id, after: files) }
        return files
    }

    /// File của một phim: trong kho, hoặc trong link chia sẻ chưa lưu.
    func file(for item: PlayItem) async throws -> PikPakFile {
        guard let id = item.server else { return try await file(id: item.fileId) }
        let share = ShareLinks.shared.share(id)
        return try await run { try await $0.file(share, id: item.fileId) }
    }

    func save(share id: String, files: [String]) async throws {
        let share = ShareLinks.shared.share(id)
        _ = try await run { try await $0.restore(share, files: files) }
    }

    /// "Lưu rồi phát": nhờ PikPak chép phim vào kho rồi chờ bản chép hiện ra.
    /// `isNew` là `false` khi trong kho vốn đã có đúng phim đó: bản đó của anh, app không bao giờ xoá.
    func copy(share id: String, file: LibraryEntry) async throws -> (file: PikPakFile, isNew: Bool) {
        let same: (PikPakFile) -> Bool = { !$0.isFolder && $0.name == file.name && (file.size == 0 || $0.size == file.size) }
        func pack() async throws -> String? { try await list(folder: "").first { $0.isFolder && $0.name == "Pack From Shared" }?.id }

        var folder = try await pack()
        var before: Set<String> = []
        if let folder { before = Set(try await list(folder: folder).filter(same).map(\.id)) }

        let share = ShareLinks.shared.share(id)
        let fileId = file.playItem.fileId
        let sent = try await run { try await $0.restore(share, files: [fileId]) }
        /// Bản mới thật thì phải nằm trong "Pack From Shared"; không chắc thì coi là phim của anh, app không xoá.
        func new(_ id: String) async throws -> (file: PikPakFile, isNew: Bool) {
            let got = try await self.file(id: id)
            if folder == nil { folder = try await pack() }
            return (got, !before.contains(id) && folder != nil && got.parentId == folder)
        }
        if !sent.file.isEmpty { return try await new(sent.file) }

        let start = Date()
        while Date().timeIntervalSince(start) < 90 {
            if !sent.task.isEmpty, let step = try? await run({ try await $0.restoreStep(sent.task) }) {
                if step.phase == "PHASE_TYPE_ERROR" { throw PikPakError.message("PikPak không lưu được: " + (step.message.isEmpty ? "kho có thể đã đầy." : step.message)) }
                if step.phase == "PHASE_TYPE_COMPLETE", !step.file.isEmpty { return try await new(step.file) }
            }
            if folder == nil { folder = try await pack() }
            if let folder {
                let found = try await list(folder: folder).filter(same)
                if let made = found.first(where: { !before.contains($0.id) }) { return try await new(made.id) }
                if let old = found.first, sent.task.isEmpty, Date().timeIntervalSince(start) > 10 { return (try await self.file(id: old.id), false) }
            }
            try await Task.sleep(for: .seconds(2.5))
        }
        throw PikPakError.message("Đã nhờ PikPak lưu nhưng chưa thấy phim trong “Pack From Shared”. Anh thử lại sau ít phút.")
    }

    /// Xoá hẳn các bản "Lưu rồi phát", không qua thùng rác, để trả lại dung lượng.
    func deleteCopies(_ ids: [String]) async throws {
        // Chỉ đụng tới bản do app tự chép, dù ai gọi hàm này.
        let mine = ids.filter { id in ShareLinks.shared.copies.contains { $0.id == id } }
        guard !mine.isEmpty else { return }
        try await run { try await $0.deleteForever(mine) }
        ShareLinks.shared.removeCopies(mine)
    }
}
