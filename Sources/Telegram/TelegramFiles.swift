import Foundation

/// Phát phim Telegram trong lúc TDLib còn đang tải: trình phát hỏi tới đâu thì bảo TDLib tải từ đó.
/// Mỗi lúc TDLib chỉ tải một file ở một chỗ, nên người đọc mới nhất được quyền chọn chỗ. Chuyển từ `Tg.source`.
actor TelegramFiles {
    static let shared = TelegramFiles()

    private var owner: [Int32: Int] = [:]
    private var readers = 0
    private let token = UUID().uuidString

    private lazy var server = LocalServer { path in
        try await TelegramFiles.shared.answer(path)
    }

    /// Địa chỉ trong máy cho VLC. `quiet`: bộ nghe phụ đề AI, không được giành chỗ tải với hình.
    func address(_ file: TelegramFile, name: String, quiet: Bool = false) async throws -> URL {
        let port = try await server.start()
        let ext = (name as NSString).pathExtension.lowercased()
        let end = ext.isEmpty ? "phim.mp4" : "phim." + ext
        guard let url = URL(string: "http://127.0.0.1:\(port)/\(token)/\(file.id)/\(file.size)/\(quiet ? 1 : 0)/\(end)") else { throw URLError(.badURL) }
        return url
    }

    private func answer(_ path: String) async throws -> LocalServer.Answer {
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count == 5, parts[0] == token, let id = Int32(parts[1]), let size = Int64(parts[2]), size > 0 else {
            return LocalServer.Answer(status: 404)
        }
        let quiet = parts[3] == "1"
        readers += 1
        let me = readers
        var reply = LocalServer.Answer(type: parts[4].hasSuffix(".mkv") ? "video/x-matroska" : "video/mp4")
        reply.stream = LocalServer.Stream(size: size, read: { try await TelegramFiles.shared.read(id, at: $0, most: $1, reader: me, quiet: quiet) },
                                          close: { Task { await TelegramFiles.shared.left(id, me) } })
        return reply
    }

    private func left(_ id: Int32, _ reader: Int) async {
        total[reader] = nil
        guard owner[id] == reader else { return }
        owner[id] = nil
        // Đóng phim rồi thì thôi tải, nhưng tua cũng đóng rồi mở lại ngay: chờ một chút.
        try? await Task.sleep(for: .seconds(8))
        guard owner[id] == nil && !saving.contains(id) else { return }
        TelegramLink.shared.tell(["@type": "cancelDownloadFile", "file_id": id, "only_if_pending": false])
        // Xem nhiều phim liền thì phần giữ tạm phình ra: đóng phim là dọn, giữ khoảng 2 GB như lúc mở app.
        if saving.isEmpty && owner.isEmpty { Task { @MainActor in TelegramModel.shared.clean(keeping: 2_000_000_000) } }
    }

    private func read(_ id: Int32, at place: Int64, most: Int, reader: Int, quiet: Bool) async throws -> Data {
        let link = TelegramLink.shared
        var waited = 0.0
        var asked = false
        if owner[id] == nil && !quiet { owner[id] = reader }
        while true {
            try Task.checkCancellation()
            if Date().timeIntervalSince(checkedSpace) > 5 {
                checkedSpace = Date()
                if let free = FileDownload.freeSpace(), free < 200_000_000 {
                    link.tell(["@type": "cancelDownloadFile", "file_id": id, "only_if_pending": false])
                    checkedSpace = .distantPast
                    throw NasError("iPhone hết chỗ trống.")
                }
            }
            let have = try await link.ask(["@type": "getFileDownloadedPrefixSize", "file_id": id, "offset": place], seconds: 20).map.number("size")
            if have > 0, let path = link.file(id)?.path, !path.isEmpty, let data = Self.piece(path, place, Int(min(Int64(most), have))), !data.isEmpty {
                total[reader] = 0
                return data
            }
            // Người đọc cũ bị tua mất chỗ chỉ được giành lại sau khi chờ lâu; bộ nghe thì chờ lâu hơn nữa.
            let mine = owner[id] == nil || owner[id] == reader
            if (mine && !asked) || waited >= (quiet ? 20 : 4) {
                owner[id] = reader
                asked = true
                waited = 0
                link.tell(["@type": "downloadFile", "file_id": id, "priority": 32, "offset": place, "limit": 0, "synchronous": false])
            }
            total[reader, default: 0] += 0.15
            if total[reader, default: 0] > 120 { throw NasError("Telegram tải quá chậm.") }
            try await Task.sleep(for: .milliseconds(150))
            waited += 0.15
        }
    }

    /// Thời gian chờ liên tục của từng người đọc.
    private var total: [Int: Double] = [:]

    private static func piece(_ path: String, _ place: Int64, _ count: Int) -> Data? {
        guard let file = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? file.close() }
        guard (try? file.seek(toOffset: UInt64(place))) != nil else { return nil }
        return try? file.read(upToCount: count)
    }

    // MARK: - Tải trọn

    private var saving: Set<Int32> = []
    var isSaving: Bool { !saving.isEmpty }
    private var checkedSpace = Date.distantPast

    /// Tải trọn một file, trả về chỗ TDLib cất. Dừng thì lần sau tải tiếp.
    func whole(_ id: Int32, priority: Int = 16, meter: DownloadMeter? = nil) async throws -> URL {
        let link = TelegramLink.shared
        saving.insert(id)
        defer { saving.remove(id) }
        func start() async throws -> TelegramFile? {
            TelegramFile(try await link.ask(["@type": "downloadFile", "file_id": id, "priority": priority, "offset": 0, "limit": 0, "synchronous": false]).map)
        }
        var file = try await start()
        var idle = 0.0
        while true {
            if let file {
                meter?.change { $0.bytes = file.downloaded; $0.size = file.size }
                if file.isDone, FileManager.default.fileExists(atPath: file.path) { return URL(filePath: file.path) }
                idle = file.isActive ? 0 : idle + 0.4
            }
            if idle > 6 {
                file = try await start()
                idle = 0
                continue
            }
            do { try await Task.sleep(for: .milliseconds(400)) } catch {
                link.tell(["@type": "cancelDownloadFile", "file_id": id, "only_if_pending": false])
                throw error
            }
            file = link.file(id) ?? file
        }
    }
}
