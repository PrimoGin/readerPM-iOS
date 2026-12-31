import Foundation

/// Một NAS vào bằng SMB, FTP hoặc WebDAV, qua địa chỉ trong nhà và/hoặc địa chỉ Tailscale.
struct NasServer: Codable, Hashable, Identifiable, Sendable {
    enum Kind: String, Codable, CaseIterable, Identifiable, Sendable {
        case smb = "SMB"
        case ftp = "FTP"
        case webdav = "WebDAV"

        var id: String { rawValue }
    }

    var id = UUID().uuidString
    var name = ""
    var kind = Kind.smb
    var lan = ""
    var tailscale = ""
    /// 0 là cổng mặc định.
    var port = 0
    /// SMB: tên share, có thể kèm thư mục con ("Phim/Phim lẻ"). FTP, WebDAV: thư mục bắt đầu.
    var path = ""
    var user = ""
    var password = ""
    var https = false
    // Để tuỳ chọn: NAS đã lưu từ bản cũ không có ba mục này.
    var qbPort: Int?
    var qbUser: String?
    var qbPassword: String?

    var hasQBittorrent: Bool { (qbPort ?? 0) > 0 }

    var defaultPort: Int {
        switch kind {
        case .smb: return 445
        case .ftp: return 21
        case .webdav: return https ? 443 : 80
        }
    }

    var actualPort: Int { port > 0 ? port : defaultPort }

    // MARK: Lưu cả danh sách (có mật khẩu) trong Keychain

    private static let key = "nas.servers"

    static func loadAll() -> [NasServer] {
        Keychain.data(key).flatMap { try? JSONDecoder().decode([NasServer].self, from: $0) } ?? []
    }

    static func saveAll(_ list: [NasServer]) throws {
        try Keychain.set(try JSONEncoder().encode(list), for: key)
    }
}

/// Một mục trên NAS. `path` tính từ thư mục bắt đầu của máy, ngăn bằng "/".
struct NasFile: Sendable {
    let name: String
    let path: String
    let isFolder: Bool
    let size: Int64
    let modified: Date?
}

struct NasError: LocalizedError {
    let text: String
    /// Sai tên hay mật khẩu: đừng thử lại, NAS có thể khoá tài khoản.
    let isLogin: Bool
    init(_ text: String, isLogin: Bool = false) { (self.text, self.isLogin) = (text, isLogin) }

    /// Lỗi đăng nhập của mọi kiểu nối. SMB báo sai mật khẩu bằng ECONNREFUSED.
    static func isLogin(_ error: Error) -> Bool {
        if let error = error as? NasError { return error.isLogin }
        return (error as? POSIXError).map { [.EACCES, .EPERM, .EAUTH, .ECONNREFUSED].contains($0.code) } ?? false
    }

    var errorDescription: String? { text }
}

enum NasPath {
    static func trim(_ path: String) -> String {
        path.replacingOccurrences(of: "\\", with: "/").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    static func join(_ a: String, _ b: String) -> String {
        [trim(a), trim(b)].filter { !$0.isEmpty }.joined(separator: "/")
    }

    static func parent(_ path: String) -> String {
        trim(path).split(separator: "/").dropLast().joined(separator: "/")
    }

    private static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    static func escape(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: unreserved) ?? text
    }

    /// Mã hoá từng đoạn cho địa chỉ, giữ dấu "/".
    static func escapePath(_ path: String) -> String {
        trim(path).split(separator: "/").map { escape(String($0)) }.joined(separator: "/")
    }
}
