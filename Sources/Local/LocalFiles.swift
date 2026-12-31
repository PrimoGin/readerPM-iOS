import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// Phim nằm trong thư mục readerPM của iPhone (mục "Trên iPhone" trong app Tệp).
enum LocalFiles {
    static var root: URL { URL.documentsDirectory }

    /// App Tệp giấu thư mục của app khi trong đó chưa có gì, anh sẽ không có chỗ để dời phim vào. Nên lúc nào cũng có sẵn "Phu de".
    static func keepVisible() {
        let note = SavedSubtitles.folder.appending(path: "Doc truoc.txt")
        guard !FileManager.default.fileExists(atPath: note.path(percentEncoded: false)) else { return }
        try? FileManager.default.createDirectory(at: SavedSubtitles.folder, withIntermediateDirectories: true)
        try? Data("Chép file phụ đề (.srt, .ass, .ssa, .vtt) vào thư mục này. Tên file có mã phim hoặc trùng tên phim thì app tự nhận.\nPhim thì để ở thư mục readerPM, bên ngoài thư mục này.\n".utf8).write(to: note)
    }

    static func url(_ path: String) -> URL {
        path.isEmpty ? root : root.appending(path: path)
    }

    /// `path` tính từ thư mục readerPM. Chạy ngoài luồng chính.
    static func list(_ path: String, in base: URL? = nil) async throws -> [NasFile] {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        let found = try FileManager.default.contentsOfDirectory(
            at: base.map { path.isEmpty ? $0 : $0.appending(path: path) } ?? url(path), includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
        return found.map { item in
            let info = try? item.resourceValues(forKeys: keys)
            let isFolder = info?.isDirectory ?? false
            return NasFile(
                name: item.lastPathComponent,
                path: NasPath.join(path, item.lastPathComponent),
                isFolder: isFolder,
                size: isFolder ? 0 : Int64(info?.fileSize ?? 0),
                modified: info?.contentModificationDate
            )
        }
    }

    static func remove(_ path: String) throws {
        guard !path.isEmpty else { return }
        try FileManager.default.removeItem(at: url(path))
        try? FileManager.default.removeItem(at: soundFile(for: url(path)))
    }

    /// Chỗ để tạm phim vừa xoá trong lúc thẻ báo còn nút Hoàn tác. Cùng ổ nên dời đi là xong ngay, không tốn thêm chỗ.
    private static var bin: URL { URL.applicationSupportDirectory.appending(path: "vua-xoa") }

    /// Dời ra chỗ tạm rồi trả về cách lấy lại và cách xoá hẳn.
    static func setAside(_ path: String) throws -> (restore: () throws -> Void, erase: () -> Void) {
        guard !path.isEmpty else { throw NasError("Không xoá được thư mục gốc.") }
        let files = FileManager.default, box = bin.appending(path: UUID().uuidString)
        try files.createDirectory(at: box, withIntermediateDirectories: true)
        let from = url(path), sound = soundFile(for: from)
        let film = box.appending(path: "phim"), voice = box.appending(path: "tieng")
        do { try files.moveItem(at: from, to: film) } catch {
            try? files.removeItem(at: box)
            throw error
        }
        try? files.moveItem(at: sound, to: voice)
        return ({
            try files.moveItem(at: film, to: from)
            try? files.moveItem(at: voice, to: sound)
            try? files.removeItem(at: box)
        }, {
            // Thư mục nhiều phim xoá lâu, đừng giữ màn hình.
            Task.detached { try? FileManager.default.removeItem(at: box) }
        })
    }

    /// App bị tắt lúc thẻ báo còn hiện: lần mở sau dọn nốt.
    static func emptyBin() {
        // Chỉ dọn những gì có sẵn lúc mở app, không đụng tới phim anh xoá sau đó.
        let old = (try? FileManager.default.contentsOfDirectory(at: bin, includingPropertiesForKeys: nil)) ?? []
        guard !old.isEmpty else { return }
        Task.detached { old.forEach { try? FileManager.default.removeItem(at: $0) } }
    }

    /// Tiếng đi kèm một phim HLS không ghép được: file ẩn nằm cạnh phim.
    static func soundFile(for film: URL) -> URL {
        film.deletingLastPathComponent().appending(path: "." + film.lastPathComponent + ".audio")
    }

    /// Dời bản chép iOS vừa đưa vào thư mục readerPM, không chép thêm lần nữa. Đã có đúng file đó thì dùng luôn.
    static func takeIn(_ copy: URL) throws -> URL {
        let had = root.appending(path: copy.lastPathComponent)
        func size(_ file: URL) -> Int { (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? -1 }
        if size(had) > 0 && size(had) == size(copy) {
            try? FileManager.default.removeItem(at: copy)
            return had
        }
        let to = freeSpot(copy.lastPathComponent)
        try FileManager.default.moveItem(at: copy, to: to)
        return to
    }

    /// Phim nằm trong thư mục readerPM, ở gốc hay thư mục con đều được.
    static func item(_ file: URL) -> PlayItem {
        let path = String(file.resolvingSymlinksInPath().path.dropFirst(root.resolvingSymlinksInPath().path.count + 1))
        return PlayItem(source: .local, fileId: path, folderId: NasPath.parent(path), name: file.lastPathComponent)
    }

    /// Tên file dài bao nhiêu byte trên đĩa. iPhone tách rời dấu của chữ Việt, chữ Nhật; mỗi tên chỉ được 255 byte.
    static func nameSize(_ text: String) -> Int { text.decomposedStringWithCanonicalMapping.utf8.count }

    /// Tên chưa ai dùng: "phim.mp4", "phim 2.mp4"...
    static func freeSpot(_ name: String) -> URL {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var spot = root.appending(path: name)
        var n = 2
        while FileManager.default.fileExists(atPath: spot.path) {
            spot = root.appending(path: base + " \(n)" + (ext.isEmpty ? "" : "." + ext))
            n += 1
        }
        return spot
    }
}

/// Video chọn từ app Ảnh: chép vào thư mục readerPM.
struct PickedVideo: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            let spot = LocalFiles.freeSpot(received.file.lastPathComponent)
            try FileManager.default.copyItem(at: received.file, to: spot)
            return PickedVideo(url: spot)
        }
    }
}
