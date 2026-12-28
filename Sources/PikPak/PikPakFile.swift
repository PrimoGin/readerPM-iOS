import Foundation

/// Trường JSON của PikPak lúc là chữ, lúc là số; đọc được cả hai.
typealias JSONMap = [String: Any]

extension Dictionary where Key == String, Value == Any {
    func text(_ key: String) -> String {
        if let s = self[key] as? String { return s }
        if let n = self[key] as? NSNumber { return n.stringValue }
        return ""
    }

    func number(_ key: String) -> Int64 {
        if let n = self[key] as? NSNumber { return n.int64Value }
        if let s = self[key] as? String { return Int64(s) ?? 0 }
        return 0
    }

    func flag(_ key: String) -> Bool { (self[key] as? NSNumber)?.boolValue ?? false }

    func object(_ key: String) -> JSONMap? { self[key] as? JSONMap }

    func list(_ key: String) -> [JSONMap] { self[key] as? [JSONMap] ?? [] }
}

/// Một thư mục hoặc file trên PikPak.
struct PikPakFile: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let kind: String
    let parentId: String
    let mimeType: String
    let category: String
    let fileExtension: String
    let size: Int64
    /// Thời điểm sửa cuối, dạng ISO 8601 như máy chủ trả; chỉ dùng để xếp thứ tự.
    let modified: String
    let height: Int
    let durationSeconds: Int64
    var webContentLink: String
    var octetLink: String
    /// Link phát của PikPak (bản gốc hoặc bản mặc định).
    var mediaLink: String
    /// Bản nhỏ nhất PikPak đã đổi sẵn: đủ để nghe tiếng mà đỡ tốn mạng.
    var smallLink = ""
    /// Mã nội dung của file.
    let gcid: String
    /// Ảnh xem trước PikPak làm sẵn.
    let thumbnail: String

    var isFolder: Bool { kind == "drive#folder" }

    var isVideo: Bool {
        category.uppercased() == "VIDEO" || mimeType.hasPrefix("video/")
            || Self.videoExtensions.contains(fileExtension)
    }

    var isSubtitle: Bool { Self.subtitleExtensions.contains(fileExtension) }

    static let subtitleExtensions: Set<String> = ["srt", "ass", "ssa", "vtt", "sub"]

    static let videoExtensions: Set<String> = [
        "mp4", "mkv", "avi", "mov", "wmv", "flv", "webm", "m4v", "ts", "m2ts", "3gp", "rmvb", "mpg", "mpeg",
    ]

    /// Link file gốc; thiếu thì dùng link phát.
    var originalLink: String {
        if !webContentLink.isEmpty { return webContentLink }
        if !octetLink.isEmpty { return octetLink }
        return mediaLink
    }

    init(json f: JSONMap) {
        id = f.text("id")
        name = f.text("name")
        gcid = f.text("hash").uppercased().trimmingCharacters(in: .whitespaces)
        thumbnail = f.text("thumbnail_link")
        kind = f.text("kind")
        parentId = f.text("parent_id")
        mimeType = f.text("mime_type")
        category = f.text("file_category")
        size = f.number("size")
        let time = f.text("modified_time")
        modified = time.isEmpty ? f.text("created_time") : time
        webContentLink = f.text("web_content_link")
        octetLink = f.object("links")?.object("application/octet-stream")?.text("url") ?? ""

        let ext = f.text("file_extension").lowercased().replacingOccurrences(of: ".", with: "")
        fileExtension = ext.isEmpty ? (name as NSString).pathExtension.lowercased() : ext

        var height: Int64 = 0
        var duration: Int64 = 0
        var chosen = ""
        var fallback = ""
        var smallest = Int64.max
        for m in f.list("medias") {
            let origin = m.flag("is_origin")
            let video = m.object("video")
            let url = m.object("link")?.text("url") ?? ""
            if url.isEmpty {
                if height == 0 { height = video?.number("height") ?? 0 }
                continue
            }
            if let video, origin || height == 0 {
                height = video.number("height")
                duration = video.number("duration")
            }
            if chosen.isEmpty && (origin || m.flag("is_default")) { chosen = url }
            if fallback.isEmpty { fallback = url }
            if !origin, let tall = video?.number("height"), tall > 0, tall < smallest {
                smallest = tall
                smallLink = url
            }
        }
        if duration == 0 { duration = f.object("params")?.number("duration") ?? 0 }
        self.height = Int(height)
        durationSeconds = duration
        mediaLink = chosen.isEmpty ? fallback : chosen
    }

    /// Dòng chữ nhỏ dưới tên: "Thư mục" hoặc "2,1 GB · 1 giờ 42 phút".
    var detail: String {
        if isFolder { return "Thư mục" }
        var parts: [String] = []
        if size > 0 { parts.append(Self.sizeText(size)) }
        if durationSeconds > 0 { parts.append(Self.durationText(durationSeconds)) }
        return parts.isEmpty ? fileExtension.uppercased() : parts.joined(separator: " · ")
    }

    static func sizeText(_ bytes: Int64) -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = Double(bytes)
        var i = 0
        while value >= 1024 && i < units.count - 1 {
            value /= 1024
            i += 1
        }
        let digits = i >= 3 ? 1 : 0
        return String(format: "%.\(digits)f", value).replacingOccurrences(of: ".", with: ",") + " " + units[i]
    }

    static func durationText(_ seconds: Int64) -> String {
        if seconds < 60 { return "\(seconds) giây" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes) phút" }
        return minutes % 60 == 0 ? "\(minutes / 60) giờ" : "\(minutes / 60) giờ \(minutes % 60) phút"
    }
}
