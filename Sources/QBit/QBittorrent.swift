import Foundation

/// Gọi qBittorrent chạy trên NAS (Web API v2): thêm magnet, xem tiến độ, dừng, xoá. iPhone không tải torrent.
actor QBittorrent {
    struct Item: Identifiable, Equatable, Sendable {
        let id: String
        let name: String
        let state: String
        let progress: Double
        let speed: Int64
        let size: Int64
        let seconds: Int64
        let path: String

        var isDone: Bool { progress >= 0.999 }
        var isStopped: Bool { state.hasPrefix("paused") || state.hasPrefix("stopped") }

        var status: String {
            if state == "error" || state == "missingFiles" { return "Lỗi trên NAS" }
            if isDone { return "Xong · " + PikPakFile.sizeText(size) }
            var parts = ["\(Int(progress * 100))% của " + PikPakFile.sizeText(size)]
            if isStopped {
                parts.append("đang dừng")
            } else if state.hasPrefix("meta") {
                parts = ["Đang lấy thông tin"]
            } else if speed > 0 {
                parts.append(PikPakFile.sizeText(speed) + "/s")
                if seconds > 0 && seconds < 8_640_000 { parts.append("còn " + PikPakFile.durationText(seconds)) }
            } else {
                parts.append("đang chờ nguồn")
            }
            return parts.joined(separator: " · ")
        }
    }

    private let user: String
    private let password: String
    private let port: Int
    private let host: @Sendable () async throws -> String
    private let session: URLSession
    private var signedIn = false

    /// `host` dò đường tới NAS (wifi nhà hoặc Tailscale) mỗi lần gọi.
    init(user: String, password: String, port: Int, host: @escaping @Sendable () async throws -> String) {
        self.user = user
        self.password = password
        self.port = port
        self.host = host
        let config = URLSessionConfiguration.ephemeral // tự giữ cookie phiên trong bộ nhớ
        config.timeoutIntervalForRequest = 15
        session = URLSession(configuration: config)
    }

    func version() async throws -> String { try await call("app/version").trimmingCharacters(in: .whitespacesAndNewlines) }

    func list() async throws -> [Item] {
        let text = try await call("torrents/info?sort=added_on&reverse=true")
        guard let all = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [JSONMap] else {
            throw NasError("qBittorrent trả dữ liệu lạ.")
        }
        return all.map { t in
            Item(id: t.text("hash"), name: t.text("name"), state: t.text("state"), progress: (t["progress"] as? NSNumber)?.doubleValue ?? 0,
                 speed: t.number("dlspeed"), size: t.number("size"), seconds: t.number("eta"), path: t.text("content_path"))
        }
    }

    /// Tải theo thứ tự từ đầu phim, để xem được sớm.
    func add(_ magnet: String) async throws {
        let answer: String
        // Bản mới trả mã 409 thay cho chữ "Fails.".
        do { answer = try await call("torrents/add", ["urls": magnet, "sequentialDownload": "true", "firstLastPiecePrio": "true"]) } catch is Conflict { answer = "Fails." }
        if answer.hasPrefix("Fails") { throw NasError("qBittorrent không nhận magnet này, có thể đã có sẵn.") }
    }

    func stop(_ id: String) async throws { try await either("torrents/stop", "torrents/pause", ["hashes": id]) }
    func start(_ id: String) async throws { try await either("torrents/start", "torrents/resume", ["hashes": id]) }

    func remove(_ id: String, files: Bool) async throws {
        _ = try await call("torrents/delete", ["hashes": id, "deleteFiles": files ? "true" : "false"])
    }

    /// qBittorrent 5 đổi tên hai lệnh dừng, chạy của bản 4.
    private func either(_ new: String, _ old: String, _ form: [String: String]) async throws {
        do { _ = try await call(new, form) } catch is Missing { _ = try await call(old, form) }
    }

    private struct Missing: Error {}
    private struct Conflict: Error {}

    private func call(_ path: String, _ form: [String: String]? = nil) async throws -> String {
        let base = "http://\(try await host()):\(port)"
        if !signedIn && !user.isEmpty { try await signIn(base) }
        var (status, text) = try await send(base, path, form)
        if status == 403 && !user.isEmpty {
            signedIn = false
            try await signIn(base)
            (status, text) = try await send(base, path, form)
        }
        if status == 404 { throw Missing() }
        if status == 409 { throw Conflict() }
        if status == 403 { throw NasError("qBittorrent đòi đăng nhập. Anh nhập tên và mật khẩu qBittorrent ở phần sửa NAS nhé.") }
        guard (200..<300).contains(status) else { throw NasError("qBittorrent trả lỗi \(status).") }
        return text
    }

    private func signIn(_ base: String) async throws {
        let (status, text) = try await send(base, "auth/login", ["username": user, "password": password])
        if status == 403 { throw NasError("qBittorrent đang tạm chặn vì đăng nhập sai nhiều lần, anh thử lại sau.") }
        // Bản 4 trả "Ok.", bản mới có thể trả trang trống.
        guard (200..<300).contains(status), !text.hasPrefix("Fails") else { throw NasError("Sai tên đăng nhập hoặc mật khẩu qBittorrent.") }
        signedIn = true
    }

    private func send(_ base: String, _ path: String, _ form: [String: String]?) async throws -> (Int, String) {
        guard let url = URL(string: base + "/api/v2/" + path) else { throw NasError("Địa chỉ qBittorrent không hợp lệ.") }
        var request = URLRequest(url: url)
        // qBittorrent từ chối yêu cầu không ghi đúng nơi gửi.
        request.setValue(base + "/", forHTTPHeaderField: "Referer")
        request.setValue(base, forHTTPHeaderField: "Origin")
        if let form {
            request.httpMethod = "POST"
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data(form.map { NasPath.escape($0.key) + "=" + NasPath.escape($0.value) }.joined(separator: "&").utf8)
        }
        do {
            let (data, response) = try await session.data(for: request)
            return ((response as? HTTPURLResponse)?.statusCode ?? 0, String(decoding: data, as: UTF8.self))
        } catch let error as URLError where error.code == .cannotConnectToHost || error.code == .timedOut {
            throw NasError("Không vào được qBittorrent ở cổng \(port) trên NAS.")
        }
    }
}
