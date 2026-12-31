import CryptoKit
import Foundation

enum PikPakError: LocalizedError {
    case api(code: Int, reason: String, message: String)
    /// PikPak đòi xác minh người thật. `signIn`: mã xác minh dùng cho bước đăng nhập, không phải cho kho.
    case needCaptcha(url: URL, signIn: Bool)
    /// Hết phiên và không tự đăng nhập lại được.
    case sessionExpired(String)
    /// Link chia sẻ có mật khẩu mà chưa nhập, hoặc nhập sai.
    case needPassCode(wrong: Bool)
    case message(String)

    var errorDescription: String? {
        switch self {
        case let .api(code, reason, message): return message.isEmpty ? "\(reason) (\(code))" : message
        case .needCaptcha: return "PikPak yêu cầu xác minh"
        case let .sessionExpired(text): return text
        case let .needPassCode(wrong): return wrong ? "Sai mật khẩu chia sẻ" : "Link này cần mật khẩu"
        case let .message(text): return text
        }
    }
}

/// Khách PikPak (API không chính thức, cùng luồng với bản web). Chuyển từ `PikPakApi.java` của bản Android.
actor PikPakAPI {
    private static let clientId = "YUMx5nI8ZU8Ap8pm"
    private static let clientSecret = "dbw2OtmVEeuUvIptb1Coyg"
    private static let clientVersion = "2.0.0"
    private static let packageName = "mypikpak.com"
    static let userAgent =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:129.0) Gecko/20100101 Firefox/129.0"
    private static let userHost = "https://user.mypikpak.com"
    private static let driveHost = "https://api-drive.mypikpak.com"
    private static let captchaRedirect = "xlaccsdk01://xbase.cloud/callback?state=harbor"

    private static let salts = [
        "C9qPpZLN8ucRTaTiUMWYS9cQvWOE",
        "+r6CQVxjzJV6LCV",
        "F",
        "pFJRC",
        "9WXYIDGrwTCz2OiVlgZa90qpECPD6olt",
        "/750aCr4lm/Sly/c",
        "RB+DT/gZCrbV",
        "",
        "CyLsf7hdkIRxRm215hl",
        "7xHvLi2tOYP0Y92b",
        "ZGTXXxu8E/MIWaEDB+Sm/",
        "1UI3",
        "E7fP5Pfijd+7K+t6Tg/NhuLq0eEUVChpJSkrKxpO",
        "ihtqpG6FMt65+Xk+tWUH2",
        "NhXXU9rg4XXdzo7u5o",
    ]

    private var session: PikPakSession
    private var refreshTask: Task<Void, Error>?
    /// Mã xác minh vừa giải cho bước đăng nhập, dùng một lần.
    private var solvedSignInCaptcha: String?
    /// Giấy vào cửa của các link chia sẻ có mật khẩu, theo mã link.
    var shareTokens: [String: String] = [:]
    /// Lỗi cất Keychain gần nhất; phiên vẫn chạy trong bộ nhớ nhưng mở lại app sẽ phải đăng nhập.
    private(set) var storageError: String?

    private let http: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 30
        c.httpShouldSetCookies = false
        c.httpCookieAcceptPolicy = .never
        return URLSession(configuration: c)
    }()

    init(session: PikPakSession) {
        self.session = session
    }

    // MARK: - Phiên

    /// Ném `needCaptcha(signIn: true)` khi phải xác minh: gọi `acceptCaptcha` rồi gọi lại hàm này.
    func login(username: String, password: String, remember: Bool) async throws {
        try await signIn(username: username, password: password)
        persist { try PikPakSession.savePassword(remember ? password : nil) }
    }

    func logout() {
        refreshTask?.cancel()
        refreshTask = nil
        solvedSignInCaptcha = nil
        var blank = PikPakSession()
        blank.deviceId = session.deviceId
        session = blank
        storageError = nil
        saveSession()
        persist { try PikPakSession.savePassword(nil) }
    }

    func forgetPassword() {
        persist { try PikPakSession.savePassword(nil) }
    }

    func acceptCaptcha(_ token: String, signIn: Bool) {
        if signIn {
            solvedSignInCaptcha = token
        } else {
            session.captchaToken = token
            session.captchaExpiry = Date().addingTimeInterval(240)
            saveSession()
        }
    }

    private func signIn(username: String, password: String) async throws {
        let captcha: String
        if let solved = solvedSignInCaptcha {
            solvedSignInCaptcha = nil
            captcha = solved
        } else {
            captcha = try await captchaInit(
                action: "POST:/v1/auth/signin",
                meta: [Self.usernameKind(username): username],
                oldToken: "",
                signIn: true
            )
        }
        var body: JSONMap = [
            "captcha_token": captcha,
            "client_id": Self.clientId,
            "client_secret": Self.clientSecret,
            "username": username,
            "password": password,
        ]
        let url = Self.userHost + "/v1/auth/signin?client_id=" + Self.clientId
        let token: JSONMap
        do {
            token = try await call("POST", url, body: body, headers: baseHeaders())
        } catch let PikPakError.api(code, reason, _) where code == 7 || reason == "permission_denied" {
            body["client_secret"] = nil
            token = try await call("POST", url, body: body, headers: baseHeaders())
        }
        try Task.checkCancellation()
        session.username = username
        session.captchaExpiry = .distantPast // kho xin mã riêng, gửi kèm mã cũ
        try saveToken(token)
    }

    private static func usernameKind(_ name: String) -> String {
        if name.range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]+$"#, options: .regularExpression) != nil { return "email" }
        if name.range(of: #"^\+?\d{9,18}$"#, options: .regularExpression) != nil { return "phone_number" }
        return "username"
    }

    private func ensureAccessToken() async throws {
        if session.accessToken.isEmpty || Date() > session.expiry { try await refreshOnce() }
    }

    /// Máy chủ chê token này: làm mới, trừ khi yêu cầu khác đã làm mới xong trong lúc chờ.
    private func refreshAfterReject(_ usedToken: String) async throws {
        if !session.accessToken.isEmpty && session.accessToken != usedToken { return }
        try await refreshOnce()
    }

    /// Mọi yêu cầu chờ chung một lần làm mới: gửi hai lần cùng một refresh token thì lần sau sẽ hỏng.
    private func refreshOnce() async throws {
        if let running = refreshTask { return try await running.value }
        let task = Task { try await self.refresh() }
        refreshTask = task
        defer { if refreshTask == task { refreshTask = nil } }
        try await task.value
    }

    /// Ba cách gửi: 0 không kèm secret; 1 kèm secret, User-Agent rỗng; 2 kèm secret, User-Agent trình duyệt.
    private func refresh() async throws {
        guard session.isLoggedIn else { throw PikPakError.sessionExpired("Anh chưa đăng nhập PikPak.") }
        let url = Self.userHost + "/v1/auth/token?client_id=" + Self.clientId
        var last: Error?
        var dead = false
        for k in 0..<3 where !dead {
            let mode = (session.refreshMode + k) % 3
            var body: JSONMap = [
                "client_id": Self.clientId,
                "grant_type": "refresh_token",
                "refresh_token": session.refreshToken,
            ]
            var headers = baseHeaders()
            if mode != 0 { body["client_secret"] = Self.clientSecret }
            if mode == 1 {
                headers["Referer"] = nil
                headers["User-Agent"] = ""
            }
            do {
                let token = try await call("POST", url, body: body, headers: headers)
                try Task.checkCancellation()
                session.refreshMode = mode
                try saveToken(token)
                return
            } catch let error as PikPakError {
                last = error
                if case let .api(code, reason, _) = error {
                    dead = reason == "invalid_grant" || code == 4126 || code == 4011
                }
            }
        }

        // Token cũ hết dùng được: đăng nhập lại bằng mật khẩu đã nhớ.
        if let password = PikPakSession.savedPassword, !session.username.isEmpty {
            // PikPak đang bận thì chờ một phút, đừng đăng nhập dồn.
            guard Date() > signInRest else { throw PikPakError.message("PikPak đang bận, chưa đăng nhập lại được. Anh thử lại sau một phút.") }
            do {
                try await signIn(username: session.username, password: password)
                return
            } catch let PikPakError.api(code, reason, message) where dead {
                if Self.isPassing(code, reason) {
                    signInRest = Date().addingTimeInterval(60)
                    throw PikPakError.message("PikPak đang bận, chưa đăng nhập lại được. \(message)")
                }
                expire()
                throw PikPakError.sessionExpired("Hết phiên và không tự đăng nhập lại được. \(message)")
            }
        }
        if dead {
            expire()
            throw PikPakError.sessionExpired(
                "Phiên PikPak đã hết hạn. Anh đăng nhập lại, bật “Ghi nhớ mật khẩu” để lần sau app tự làm.")
        }
        throw last ?? PikPakError.message("Không làm mới được phiên đăng nhập")
    }

    private var signInRest = Date.distantPast

    /// Lỗi tạm thời của máy chủ, không phải sai mật khẩu: đừng đăng xuất.
    static func isPassing(_ code: Int, _ reason: String) -> Bool {
        let reason = reason.lowercased()
        return (500...599).contains(code) || [429, 4, 8, 10, 13, 14].contains(code)
            || ["unavailable", "internal", "exhausted", "limit", "busy", "deadline", "aborted", "too_many", "timeout", "http 5"].contains { reason.contains($0) }
    }

    private func expire() {
        session.accessToken = ""
        session.refreshToken = ""
        saveSession()
    }

    private func saveToken(_ token: JSONMap) throws {
        let access = token.text("access_token")
        let refresh = token.text("refresh_token")
        if access.isEmpty || refresh.isEmpty {
            throw PikPakError.message("Đăng nhập thất bại: máy chủ không trả token")
        }
        let life = token.number("expires_in")
        session.accessToken = access
        session.refreshToken = refresh
        session.expiry = Date().addingTimeInterval(Double(life > 0 ? life : 7200) - 60)
        let sub = token.text("sub")
        if !sub.isEmpty { session.userId = sub }
        saveSession()
    }

    private func saveSession() {
        let current = session
        persist { try current.save() }
    }

    private func persist(_ work: () throws -> Void) {
        do { try work() } catch { storageError = error.localizedDescription }
    }

    // MARK: - Kho

    /// Mọi mục trong thư mục ("" là gốc); xếp thứ tự ở `Catalog`.
    func list(folder: String) async throws -> [PikPakFile] {
        var out: [PikPakFile] = []
        var page = ""
        for _ in 0..<200 {
            var q: [(String, String)] = []
            if !folder.isEmpty { q.append(("parent_id", folder)) }
            q.append(("thumbnail_size", "SIZE_MEDIUM"))
            q.append(("limit", "500"))
            q.append(("with_audit", "true"))
            q.append(("filters", #"{"phase":{"eq":"PHASE_TYPE_COMPLETE"},"trashed":{"eq":false}}"#))
            q.append(("page_token", page))
            let res = try await drive("GET", "/drive/v1/files", query: q)
            let files = res.list("files")
            out += files.map(PikPakFile.init(json:))
            page = res.text("next_page_token")
            if page.isEmpty || files.isEmpty { break }
        }
        return out
    }

    /// Một file kèm link tải và link phát còn mới.
    func file(id: String) async throws -> PikPakFile {
        let path = "/drive/v1/files/" + id
        func query(_ usage: String) -> [(String, String)] {
            [("_magic", "2021"), ("usage", usage), ("thumbnail_size", "SIZE_LARGE")]
        }
        var f = PikPakFile(json: try await drive("GET", path, query: query("CACHE")))
        if f.originalLink.isEmpty {
            let g = PikPakFile(json: try await drive("GET", path, query: query("FETCH")))
            f.mediaLink = g.mediaLink
            f.webContentLink = g.webContentLink
            f.octetLink = g.octetLink
        }
        return f
    }

    /// Phụ đề AI của PikPak: nơi gửi tiếng phim lên, và hạn mức còn lại.
    func voice(fileId: String) async throws -> PikPakVoice {
        let film = try await file(id: fileId)
        guard !film.gcid.isEmpty else { throw PikPakError.message("PikPak không cho mã nội dung của phim này") }
        let answer = try await drive("GET", "/subsrelay/v1/node", query: [("gcid", film.gcid), ("accept_protocol", "default_v1.0")])
        let node = answer.object("data").flatMap { $0["url"] == nil ? nil : $0 } ?? answer
        PikPakTrace.shared.shape("chỗ gửi", node)
        PikPakTrace.shared.node(node)
        guard let socket = URL(string: node.text("url")), socket.scheme?.hasPrefix("ws") == true else {
            throw PikPakError.message("PikPak không trả địa chỉ phụ đề AI")
        }
        let quota = node.object("quota") ?? [:]
        if quota.flag("exceeded") { throw PikPakError.message(PikPakVoice.explain("quota_exceeded", "")) }
        let limit = quota.number("limit"), left = max(0, limit - quota.number("usage"))
        return PikPakVoice(socket: socket, token: session.accessToken, gcid: film.gcid, fileId: fileId,
                           quota: limit > 0 ? "còn \(left / 60)/\(limit / 60) phút PikPak" : "")
    }

    /// Gọi kho; tự làm mới token và xin lại captcha, mỗi thứ một lần.
    func drive(_ method: String, _ path: String, query: [(String, String)] = [],
                       body: JSONMap? = nil) async throws -> JSONMap {
        var refreshed = false
        var recaptcha = false
        while true {
            try await ensureAccessToken()
            let captcha = try await currentCaptcha(action: method + ":" + path)
            let usedToken = session.accessToken
            var headers = baseHeaders()
            headers["Authorization"] = "Bearer " + usedToken
            headers["x-captcha-token"] = captcha
            let url = Self.driveHost + path + (query.isEmpty ? "" : "?" + Self.encode(query))
            let (status, json) = try await send(method, url, body: body, headers: headers)
            let code = Int(json.number("error_code"))
            if code == 0 && (200..<300).contains(status) { return json }
            if !refreshed && ([16, 4121, 4122].contains(code) || status == 401) {
                refreshed = true
                try await refreshAfterReject(usedToken)
                continue
            }
            if !recaptcha && ([9, 4002].contains(code) || json.text("error") == "captcha_invalid") {
                recaptcha = true
                session.captchaToken = ""
                session.captchaExpiry = .distantPast
                continue
            }
            throw Self.apiError(json, status)
        }
    }

    // MARK: - Captcha

    private func currentCaptcha(action: String) async throws -> String {
        if !session.captchaToken.isEmpty && Date() < session.captchaExpiry { return session.captchaToken }
        let timestamp = String(Int64(Date().timeIntervalSince1970 * 1000))
        return try await captchaInit(
            action: action,
            meta: [
                "captcha_sign": Self.captchaSign(deviceId: session.deviceId, timestamp: timestamp),
                "client_version": Self.clientVersion,
                "package_name": Self.packageName,
                "timestamp": timestamp,
                "user_id": session.userId,
            ],
            oldToken: session.captchaToken,
            signIn: false
        )
    }

    private func captchaInit(action: String, meta: [String: String], oldToken: String,
                             signIn: Bool) async throws -> String {
        let body: JSONMap = [
            "action": action,
            "captcha_token": oldToken,
            "client_id": Self.clientId,
            "device_id": session.deviceId,
            "meta": meta,
            "redirect_uri": Self.captchaRedirect,
        ]
        let res = try await call("POST", Self.userHost + "/v1/shield/captcha/init?client_id=" + Self.clientId,
                                 body: body, headers: baseHeaders())
        let page = res.text("url")
        if !page.isEmpty {
            guard let url = URL(string: page) else { throw PikPakError.message("Trang xác minh không mở được") }
            throw PikPakError.needCaptcha(url: url, signIn: signIn)
        }
        let token = res.text("captcha_token")
        if token.isEmpty { throw PikPakError.message("Không lấy được captcha token") }
        let life = res.number("expires_in")
        session.captchaToken = token
        session.captchaExpiry = Date().addingTimeInterval(Double(life > 0 ? life : 300) - 15)
        saveSession()
        return token
    }

    static func captchaSign(deviceId: String, timestamp: String) -> String {
        var s = clientId + clientVersion + packageName + deviceId + timestamp
        for salt in salts {
            s = Insecure.MD5.hash(data: Data((s + salt).utf8)).map { String(format: "%02x", $0) }.joined()
        }
        return "1." + s
    }

    // MARK: - HTTP

    private func baseHeaders() -> [String: String] {
        [
            "User-Agent": Self.userAgent,
            "Referer": "https://mypikpak.com/",
            "Content-Type": "application/json; charset=utf-8",
            "x-client-id": Self.clientId,
            "x-client-version": Self.clientVersion,
            "x-device-id": session.deviceId,
        ]
    }

    /// Gửi và ném lỗi nếu máy chủ báo lỗi.
    private func call(_ method: String, _ url: String, body: JSONMap?,
                      headers: [String: String]) async throws -> JSONMap {
        let (status, json) = try await send(method, url, body: body, headers: headers)
        if json.number("error_code") != 0 || status >= 400 { throw Self.apiError(json, status) }
        return json
    }

    private func send(_ method: String, _ address: String, body: JSONMap?,
                      headers: [String: String]) async throws -> (Int, JSONMap) {
        guard let url = URL(string: address) else { throw PikPakError.message("Địa chỉ không hợp lệ") }
        var request = URLRequest(url: url)
        request.httpMethod = method
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await http.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if data.isEmpty { return (status, [:]) }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? JSONMap else {
            throw PikPakError.message("Phản hồi lạ từ máy chủ (HTTP \(status))")
        }
        return (status, json)
    }

    private static func apiError(_ json: JSONMap, _ status: Int) -> PikPakError {
        let code = json["error_code"] == nil ? status : Int(json.number("error_code"))
        let reason = json.text("error").isEmpty ? "HTTP \(status)" : json.text("error")
        let text = json.text("error_description")
        return .api(code: code, reason: reason, message: text.isEmpty ? "" : "\(text) [\(reason) \(code)]")
    }

    private static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    private static func encode(_ query: [(String, String)]) -> String {
        query.map { name, value in
            name + "=" + (value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? "")
        }.joined(separator: "&")
    }
}
