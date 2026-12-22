import Foundation
import WebKit

/// yt-dlp chạy bằng Python nằm trong app: chỉ đọc trang để lấy link, việc xem và tải do app lo. Python chỉ bật khi cần.
final class YtDlp: @unchecked Sendable {
    static let shared = YtDlp()

    struct Choice: Codable, Equatable, Sendable {
        let label: String
        let height: Int
        let size: Int64
        let url: String
        /// Tiếng nằm ở file riêng; trống là đã có trong hình.
        let audio: String
        let headers: [String: String]
    }

    struct List: Codable, Equatable, Sendable {
        let url: String
        let headers: [String: String]
    }

    struct Film: Codable, Sendable {
        let title: String
        let seconds: Int
        let live: Bool
        let choices: [Choice]
        let lists: [List]
        let locked: Bool
    }

    private struct Reply: Decodable {
        var error: String?
        var films: [Film]?
        var version: String?
        var changed: Bool?
    }

    /// Mỗi lúc một việc, ngoài luồng chính.
    private let queue = DispatchQueue(label: "readerpm.ytdlp", qos: .userInitiated)
    private var started = false

    /// Bản yt-dlp anh tự cập nhật, dùng thay bản kèm app.
    private static var newer: URL { URL.applicationSupportDirectory.appending(path: "yt-dlp").appending(path: "yt_dlp") }

    func extract(_ address: String, referer: String, cookies: String) async throws -> [Film] {
        var ask = ["do": "extract", "url": address, "referer": referer, "cookies": cookies,
                   "cache": URL.cachesDirectory.appending(path: "yt-dlp").path]
        if let port = WebTunnel.shared.port { ask["proxy"] = "http://127.0.0.1:\(port)" }
        return try await call(ask).films ?? []
    }

    func version() async throws -> String { try await call(["do": "version"]).version ?? "?" }

    /// Trả về phiên bản mới; `nil` là đang dùng bản mới nhất rồi.
    func update() async throws -> String? {
        let reply = try await call(["do": "update", "home": Self.newer.path])
        return reply.changed == true ? reply.version : nil
    }

    private func call(_ ask: [String: String]) async throws -> Reply {
        let text = String(decoding: try JSONEncoder().encode(ask), as: UTF8.self)
        let answer: String = try await withCheckedThrowingContinuation { done in
            queue.async { done.resume(with: Result { try self.run(text) }) }
        }
        let reply = try JSONDecoder().decode(Reply.self, from: Data(answer.utf8))
        if let error = reply.error { throw NasError(Self.friendly(error)) }
        return reply
    }

    private func run(_ text: String) throws -> String {
        try start()
        var failed: Int32 = 0
        guard let raw = pybridge_call("rpm_ytdl", "run", text, &failed) else { throw NasError("Python không trả lời.") }
        defer { pybridge_free(raw) }
        let answer = String(cString: raw)
        if failed != 0 { throw NasError("Python báo lỗi: " + answer) }
        return answer
    }

    private func start() throws {
        if started { return }
        let home = Bundle.main.bundleURL.appending(path: "python")
        let cache = URL.cachesDirectory.appending(path: "pycache")
        for folder in [cache, Self.newer.deletingLastPathComponent()] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        // Cập nhật app có kèm yt-dlp mới hơn thì bỏ bản cũ đã tải.
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        if UserDefaults.standard.string(forKey: "ytdlp.app") != build {
            try? FileManager.default.removeItem(at: Self.newer)
            try? FileManager.default.removeItem(at: cache)
            UserDefaults.standard.set(build, forKey: "ytdlp.app")
        }
        let paths = [
            home.appending(path: "lib/python3.13").path, home.appending(path: "lib/python3.13/lib-dynload").path,
            Self.newer.deletingLastPathComponent().path, home.appending(path: "site").path,
        ]
        let copies = paths.map { strdup($0) }
        defer { copies.forEach { free($0) } }
        let list = copies.map { UnsafePointer<CChar>($0) }
        if let raw = pybridge_start(home.path, Bundle.main.executablePath ?? "", cache.path, list, Int32(list.count)) {
            defer { pybridge_free(raw) }
            throw NasError("Python không bật được: " + String(cString: raw))
        }
        started = true
    }

    private static func friendly(_ error: String) -> String {
        if error.contains("Unsupported URL") { return "yt-dlp chưa hỗ trợ trang này." }
        if error.contains("CERTIFICATE_VERIFY_FAILED") { return "Chứng chỉ của trang không hợp lệ." }
        if error.contains("timed out") { return "Trang trả lời quá lâu." }
        return "yt-dlp: " + error
    }

    /// Cookie của trang trong trình duyệt, theo kiểu file yt-dlp đọc được. Chỉ lấy cookie của đúng trang đó.
    @MainActor
    static func cookies(for address: String) async -> String {
        let site = WebAddress.site(address)
        guard !site.isEmpty else { return "" }
        let own = await WKWebsiteDataStore.default().httpCookieStore.allCookies().filter {
            let domain = $0.domain.hasPrefix(".") ? String($0.domain.dropFirst()) : $0.domain
            return domain == site || domain.hasSuffix("." + site)
        }
        guard !own.isEmpty else { return "" }
        let lines = own.map { c in
            [(c.isHTTPOnly ? "#HttpOnly_" : "") + c.domain, c.domain.hasPrefix(".") ? "TRUE" : "FALSE", c.path,
             c.isSecure ? "TRUE" : "FALSE", String(Int(c.expiresDate?.timeIntervalSince1970 ?? 0)), c.name, c.value]
                .joined(separator: "\t")
        }
        return "# Netscape HTTP Cookie File\n" + lines.joined(separator: "\n") + "\n"
    }
}
