import Foundation

/// Tìm mã phim trong tên file, ví dụ ABC-123. Chuyển từ `JavCode` của readerPM.
enum MovieCode {
    /// Chữ trông giống mã nhưng là chuẩn nén, độ phân giải, tên trang...
    private static let blocked: Set<String> = [
        "MP", "MKV", "AVI", "HEVC", "AVC", "AAC", "AC", "DTS", "FLAC", "WEB", "WEBDL", "WEBRIP", "HDR", "SDR", "BD", "BDRIP",
        "DVD", "DVDRIP", "FHD", "UHD", "HD", "SD", "VR", "CH", "PART", "CD", "DISC", "EP", "VOL", "SEASON", "S", "E", "X", "H",
        "AV", "COM", "NET", "TOP", "PPV", "FC", "PT", "BIT", "FPS", "KBPS", "MBPS", "LTX", "UNCENSORED", "LEAK",
    ]

    static func find(_ name: String) -> String? {
        var n = name
        // "trang.com@ABC-123.mp4"
        if let at = n.lastIndex(of: "@"), n.index(after: at) < n.endIndex { n = String(n[n.index(after: at)...]) }
        n = n.replacing(#/\b[\w-]+\.(com|net|org|cc|tv|me|xyz|vip|club|top|la|io)\b/#.ignoresCase(), with: " ")
        n = n.replacing(#/\.(mp4|mkv|avi|wmv|mov|ts|m2ts|flv|webm|m4v|rmvb|iso|srt|ass|ssa|vtt)$/#.ignoresCase(), with: "")
        n = n.replacing(#/\b(\d{3,4}p|[hx]\.?26[45]|4k|8k|60fps)\b/#.ignoresCase(), with: " ")

        if let m = n.firstMatch(of: #/FC2[\s_-]*(?:PPV)?[\s_-]*(\d{5,8})/#.ignoresCase()) { return "FC2-PPV-" + m.1 }
        for m in n.matches(of: #/(^|[^\p{L}0-9])([A-Za-z]{2,7})([-_ ])(\d{2,5})(?!\d)/#) {
            // Cách nhau bằng dấu trống thì chỉ nhận chữ in hoa và không phải năm: "Phim hay 2024" không phải mã.
            if m.3 == " ", m.2.contains(where: \.isLowercase) || (1900...2099).contains(Int(m.4) ?? 0) { continue }
            if let code = format(m.2, m.4) { return code }
        }
        for m in n.matches(of: #/(^|[^\p{L}0-9])([A-Za-z]{2,6})(\d{3,5})(?![\dA-Za-z])/#) {
            if let code = format(m.2, m.3) { return code }
        }
        // Kiểu 1abc00123 hoặc h_1234abc00123.
        if let m = n.lowercased().firstMatch(of: #/(^|[^a-z])(?:h_\d+|\d{1,3})([a-z]{2,6})(\d{5})(?!\d)/#) { return format(m.2, m.3) }
        return nil
    }

    private static func format(_ letters: Substring, _ digits: Substring) -> String? {
        let name = letters.uppercased()
        guard !blocked.contains(name), let number = Int(digits) else { return nil }
        // 00123 thành 123, giữ ít nhất ba số; số không ở đầu của mã 4-5 số thật thì hiếm.
        let short = String(number)
        return name + "-" + String(repeating: "0", count: max(0, 3 - short.count)) + short
    }

    /// Mã của kho DMM: ABC-123 thành abc00123.
    static func contentId(_ code: String) -> String {
        let parts = code.lowercased().split(separator: "-")
        guard parts.count == 2 else { return code.lowercased() }
        return "\(parts[0])" + String(repeating: "0", count: max(0, 5 - parts[1].count)) + "\(parts[1])"
    }
}
