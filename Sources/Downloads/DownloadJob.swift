import Foundation

/// Một việc tải, ghi ra đĩa để mở lại app thì tải tiếp. Không chứa cookie; cookie lấy lại từ trình duyệt lúc tải.
struct DownloadJob: Codable, Identifiable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable { case file, hls }

    enum State: String, Codable, Sendable {
        /// Chờ tới lượt, hoặc bị ngắt vì rời app: tự chạy lại.
        case waiting
        case running
        /// Anh bấm tạm dừng: chờ anh bấm tiếp.
        case paused
        case failed
        case done
    }

    var id = UUID()
    var name: String
    var kind: Kind
    var url: URL
    /// Luồng tiếng riêng (HLS, hoặc file tiếng yt-dlp tìm thấy).
    var audio: URL?
    var headers: [String: String] = [:]
    /// Trang đã bắt được phim, để mở lại lấy link mới khi link cũ hết hạn.
    var page: URL?
    /// Phim trên PikPak: link mau hết hạn nên mỗi lần tải lại xin link mới.
    var item: PlayItem?

    var state = State.waiting
    var message: String?
    var bytes: Int64 = 0
    var size: Int64 = 0
    var pieces = 0
    var totalPieces = 0
    /// Tên file trong thư mục readerPM khi đã xong.
    var saved: String?
    var date = Date()

    var progress: Double {
        if state == .done { return 1 }
        if size > 0 { return min(1, Double(bytes) / Double(size)) }
        return totalPieces > 0 ? Double(pieces) / Double(totalPieces) : 0
    }

    /// Cùng một phim vừa bắt lại từ trang cũ, chỉ khác link.
    func isSameFilm(as other: DownloadJob) -> Bool {
        guard item == nil, other.item == nil, name == other.name else { return false }
        if let page, let place = other.page { return page == place }
        return headers["Referer"] == other.headers["Referer"]
    }

    /// Nơi cất phần đang tải.
    var folder: URL { DownloadJob.home.appending(path: id.uuidString) }

    static let home = URL.applicationSupportDirectory.appending(path: "downloads")
}

/// Số liệu đang chạy, luồng tải ghi và giao diện đọc mỗi nửa giây.
final class DownloadMeter: @unchecked Sendable {
    struct Reading: Sendable {
        var bytes: Int64 = 0
        var size: Int64 = 0
        var pieces = 0
        var totalPieces = 0
        var note: String?
    }

    private let lock = NSLock()
    private var reading = Reading()

    var now: Reading {
        lock.lock()
        defer { lock.unlock() }
        return reading
    }

    func change(_ edit: (inout Reading) -> Void) {
        lock.lock()
        edit(&reading)
        lock.unlock()
    }
}
