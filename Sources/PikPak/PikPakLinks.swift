import Foundation

/// Link chia sẻ của người khác: https://mypikpak.com/s/VOxxxx, có thể kèm mật khẩu.
struct PikPakShare: Identifiable, Hashable, Sendable {
    let id: String
    var passCode = ""
}

/// Bên trong một link chia sẻ. `token`: giấy vào cửa của link có mật khẩu.
struct PikPakShareContent: Sendable {
    let files: [PikPakFile]
    let token: String
}

/// Một việc trong "Tải ngoại tuyến" của PikPak.
struct PikPakTask: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let phase: String
    let message: String
    let progress: Int
    let size: Int64

    var isDone: Bool { phase == "PHASE_TYPE_COMPLETE" }
    var isFailed: Bool { phase == "PHASE_TYPE_ERROR" }
}

/// Tách các link trong một đoạn chữ dán vào.
struct PastedLinks {
    var shares: [PikPakShare] = []
    /// Link thường, magnet, ed2k: gửi cho PikPak tự tải.
    var downloads: [String] = []

    init(_ text: String) {
        for part in text.split(whereSeparator: \.isWhitespace).map(String.init) {
            if let m = part.firstMatch(of: #/mypikpak\.(?:com|net)/s/([A-Za-z0-9_-]+)/#) {
                let id = String(m.1)
                let pass = part.firstMatch(of: #/[?&#](?:pwd|password|pass_code|code)=([^&#\s]+)/#).map { String($0.1) }
                if !shares.contains(where: { $0.id == id }) { shares.append(PikPakShare(id: id, passCode: pass ?? "")) }
                continue
            }
            let low = part.lowercased()
            let known = ["http://", "https://", "magnet:?", "ed2k://"].contains { low.hasPrefix($0) }
            if known && !downloads.contains(part) { downloads.append(part) }
        }
    }

    var isEmpty: Bool { shares.isEmpty && downloads.isEmpty }
}

extension PikPakAPI {
    /// Nhờ PikPak tải một link về kho; máy chủ PikPak tải, iPhone không tải.
    func addOffline(_ link: String) async throws {
        _ = try await drive("POST", "/drive/v1/files", body: [
            "kind": "drive#file",
            "name": "",
            "upload_type": "UPLOAD_TYPE_URL",
            "url": ["url": link],
            "folder_type": "DOWNLOAD",
        ])
    }

    /// Dung lượng kho: tổng và đã dùng.
    func quota() async throws -> (total: Int64, used: Int64) {
        let q = try await drive("GET", "/drive/v1/about", query: []).object("quota") ?? [:]
        return (q.number("limit"), q.number("usage"))
    }

    func offlineTasks() async throws -> [PikPakTask] {
        let phases = "PHASE_TYPE_RUNNING,PHASE_TYPE_ERROR,PHASE_TYPE_COMPLETE,PHASE_TYPE_PENDING"
        let res = try await drive("GET", "/drive/v1/tasks", query: [
            ("type", "offline"),
            ("thumbnail_size", "SIZE_SMALL"),
            ("limit", "40"),
            ("filters", #"{"phase":{"in":""# + phases + #""}}"#),
        ])
        return res.list("tasks").map { t in
            let name = t.text("name")
            return PikPakTask(
                id: t.text("id"),
                name: name.isEmpty ? t.text("file_name") : name,
                phase: t.text("phase"),
                message: t.text("message"),
                progress: Int(t.number("progress")),
                size: t.number("file_size")
            )
        }
    }

    /// Các mục ở ngoài cùng của một link chia sẻ.
    func open(_ share: PikPakShare) async throws -> PikPakShareContent {
        var token = ""
        var out: [PikPakFile] = []
        var page = ""
        for _ in 0..<200 {
            let res = try await drive("GET", "/drive/v1/share/detail", query: [
                ("parent_id", ""),
                ("share_id", share.id),
                ("thumbnail_size", "SIZE_MEDIUM"),
                ("with_audit", "true"),
                ("limit", "100"),
                ("filters", #"{"phase":{"eq":"PHASE_TYPE_COMPLETE"},"trashed":{"eq":false}}"#),
                ("page_token", page),
                ("pass_code_token", token),
            ])
            let status = res.text("share_status")
            if status == "PASS_CODE_EMPTY" || status == "PASS_CODE_ERROR" {
                guard token.isEmpty, !share.passCode.isEmpty else {
                    throw PikPakError.needPassCode(wrong: !share.passCode.isEmpty)
                }
                token = try await passToken(share)
                out = []
                page = ""
                continue
            }
            guard status.isEmpty || status == "OK" else {
                let text = res.text("share_status_text")
                throw PikPakError.message(text.isEmpty ? "Link chia sẻ không dùng được (\(status))" : text)
            }
            let files = res.list("files")
            out += files.map(PikPakFile.init(json:))
            page = res.text("next_page_token")
            if page.isEmpty || files.isEmpty { break }
        }
        return PikPakShareContent(files: out, token: token)
    }

    private func passToken(_ share: PikPakShare) async throws -> String {
        let res = try await drive("GET", "/drive/v1/share", query: [
            ("share_id", share.id),
            ("pass_code", share.passCode),
            ("thumbnail_size", "SIZE_MEDIUM"),
            ("limit", "100"),
        ])
        let token = res.text("pass_code_token")
        if token.isEmpty { throw PikPakError.needPassCode(wrong: true) }
        return token
    }

    /// Lưu các mục của link chia sẻ vào kho; PikPak đặt chúng ở thư mục "Pack From Shared".
    func save(_ share: PikPakShare, token: String, fileIds: [String]) async throws {
        _ = try await drive("POST", "/drive/v1/share/restore", body: [
            "share_id": share.id,
            "pass_code_token": token,
            "file_ids": fileIds,
        ])
    }
}
