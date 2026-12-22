import CryptoKit
import Foundation

/// Danh sách HLS trang chỉ giữ trong bộ nhớ (blob:), không có địa chỉ để tải: ghi ra máy để xem và tải như link thường.
enum SavedPlaylist {
    private static let home = URL.applicationSupportDirectory.appending(path: "playlists")

    static func save(_ text: String) -> URL? {
        let files = FileManager.default
        try? files.createDirectory(at: home, withIntermediateDirectories: true)
        // Dọn danh sách cũ hơn một tháng.
        let old = Date().addingTimeInterval(-30 * 86_400)
        for file in (try? files.contentsOfDirectory(at: home, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] {
            if let date = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate, date < old {
                try? files.removeItem(at: file)
            }
        }
        let name = SHA256.hash(data: Data(text.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        let target = home.appending(path: name + ".m3u8")
        do { try Data(text.utf8).write(to: target, options: .atomic) } catch { return nil }
        return target
    }

    /// Cập nhật app thì iOS đổi chỗ thư mục, nên chỉ tin tên file trong địa chỉ đã nhớ.
    static func read(_ url: URL) throws -> String {
        do {
            return String(decoding: try Data(contentsOf: home.appending(path: url.lastPathComponent)), as: UTF8.self)
        } catch { throw NasError("Danh sách phim này không còn, anh mở lại trang để bắt lại.") }
    }
}
