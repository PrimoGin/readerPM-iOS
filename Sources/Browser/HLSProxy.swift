import Foundation

/// Đưa luồng HLS cho VLC qua máy chủ trong máy: danh sách được viết lại để trỏ về đây, từng mẩu được tải với đúng
/// tên trang và cookie, giải mã AES-128, bỏ phần "đầu giả" trước hình thật. Dùng cho mọi link HLS, không riêng
/// trang nào. Chuyển từ `HlsProxy` của readerPM. Mỗi lúc một phim.
actor HLSProxy {
    static let shared = HLSProxy()

    private enum Thing {
        case list(URL)
        case piece(HLSSegments.Piece)
        case start(HLSSegments.Start)
    }

    /// Bình thường giữ 16 mẩu. Bật phụ đề AI thì bộ nghe chạy trước hình tới 20 phút: giữ nhiều hơn để trình phát
    /// dùng lại, khỏi tải mỗi mẩu hai lần.
    private var keepCount = 16
    /// Mỗi kết nối của máy chủ phim thường chậm: tải năm mẩu cùng lúc thì theo kịp hình.
    private static let aheadCount = 5

    private let server = LocalServer { try await HLSProxy.shared.answer($0) }
    private var port: UInt16 = 0
    /// Đổi theo từng phim; app khác trong máy không đoán được địa chỉ.
    private var token = ""
    private var headers: [String: String] = [:]
    private var things: [Thing] = []
    private var ids: [String: Int] = [:]
    /// Danh sách đã tải lúc mở, dùng một lần: có trang chỉ cho lấy một lần.
    private var first: (url: URL, text: String, base: URL)?
    /// Danh sách của phim trọn vẹn (không phải trực tiếp): không đổi nữa nên khỏi hỏi lại máy chủ.
    private var texts: [URL: (text: String, base: URL)] = [:]
    private var keys = HLSDownload.Keys()
    private var folder = URL.temporaryDirectory.appending(path: "hls-proxy")
    private var working: [Int: Task<Void, Error>] = [:]
    /// Các mẩu đang có trên đĩa, mới dùng nhất đứng cuối.
    private var kept: [Int] = []

    /// Địa chỉ trong máy để VLC mở.
    func open(_ url: URL, headers: [String: String]) async throws -> URL {
        close()
        let (text, base) = try await HLSDownload.text(url, headers)
        guard text.contains("#EXTM3U") || text.contains("#EXTINF") else { throw NasError("Link này không phải HLS.") }
        port = try await server.start()
        token = UUID().uuidString
        self.headers = headers
        folder = URL.temporaryDirectory.appending(path: "hls-proxy").appending(path: token)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        first = (url, text, base)
        guard let address = URL(string: list(url)) else { throw URLError(.badURL) }
        return address
    }

    func close() {
        working.values.forEach { $0.cancel() }
        working = [:]
        kept = []
        things = []
        ids = [:]
        first = nil
        texts = [:]
        keepCount = 16
        token = ""
        keys = HLSDownload.Keys()
        try? FileManager.default.removeItem(at: URL.temporaryDirectory.appending(path: "hls-proxy"))
    }

    /// Có thêm người đọc chạy trước (phụ đề AI). iPhone gần đầy thì thôi.
    func readsAhead() {
        let free = (try? URL.temporaryDirectory.resourceValues(forKeys: [.volumeAvailableCapacityKey]))?.volumeAvailableCapacity ?? 0
        if free > 3_000_000_000 { keepCount = 400 }
    }

    // MARK: - Trả lời VLC

    private func answer(_ path: String) async throws -> LocalServer.Answer {
        let parts = path.split(separator: "/")
        guard !token.isEmpty, parts.count >= 2, parts[0] == token, let id = Int(parts[1]), things.indices.contains(id) else {
            return LocalServer.Answer(status: 404)
        }
        if case let .list(url) = things[id] {
            let mine = token
            let got: (text: String, base: URL)
            if let first, first.url == url {
                self.first = nil
                got = (first.text, first.base)
            } else if let had = texts[url] {
                got = had
            } else {
                got = try await HLSDownload.text(url, headers)
            }
            guard mine == token else { return LocalServer.Answer(status: 404) }
            if got.text.contains("#EXT-X-ENDLIST") || got.text.contains("#EXT-X-STREAM-INF") { texts[url] = got }
            return LocalServer.Answer(type: "application/vnd.apple.mpegurl", body: Data(try rewrite(got.text, base: got.base).utf8))
        }
        let data = try await load(id)
        ahead(of: id)
        let name = parts.last.map(String.init) ?? ""
        return LocalServer.Answer(type: Self.types[(name as NSString).pathExtension] ?? "application/octet-stream", body: data)
    }

    private static let types = [
        "ts": "video/mp2t", "mp4": "video/mp4", "m4s": "video/mp4", "m4a": "audio/mp4", "aac": "audio/aac",
        "mp3": "audio/mpeg", "vtt": "text/vtt", "webvtt": "text/vtt",
    ]

    private func place(_ id: Int) -> URL { folder.appending(path: "\(id)") }

    private func load(_ id: Int) async throws -> Data {
        let mine = token
        if !kept.contains(id) {
            if let running = working[id] {
                try await running.value
            } else {
                let task = fetch(things[id], to: place(id))
                working[id] = task
                do {
                    try await task.value
                } catch {
                    if mine == token { working[id] = nil }
                    throw error
                }
                if mine == token {
                    working[id] = nil
                    keep(id)
                }
            }
        } else {
            keep(id)
        }
        guard mine == token else { throw CancellationError() }
        // Mẩu vừa bị dọn trong lúc chờ (hiếm): mở hỏng thì VLC hỏi lại.
        return try Data(contentsOf: place(id), options: .mappedIfSafe)
    }

    private func fetch(_ thing: Thing, to target: URL) -> Task<Void, Error> {
        let headers = headers, keys = keys
        return Task.detached {
            let data: Data
            switch thing {
            case .list: throw URLError(.badURL)
            case let .piece(p): data = try await HLSDownload.piece(p, headers, keys)
            case let .start(s): data = try await DownloadNet.piece(s.url, headers, range: s.range)
            }
            try Task.checkCancellation()
            try data.write(to: target, options: .atomic)
        }
    }

    private func keep(_ id: Int) {
        kept.removeAll { $0 == id }
        kept.append(id)
        while kept.count > keepCount { try? FileManager.default.removeItem(at: place(kept.removeFirst())) }
    }

    /// Tải trước vài mẩu kế (cùng một danh sách thì số đi liền nhau).
    private func ahead(of id: Int) {
        for next in (id + 1)..<(id + 1 + Self.aheadCount) where things.indices.contains(next) {
            guard case .piece = things[next], !kept.contains(next), working[next] == nil else { continue }
            Task { _ = try? await self.load(next) }
        }
    }

    // MARK: - Viết lại danh sách

    private func add(_ thing: Thing, key: String, name: String) -> String {
        let id: Int
        if let known = ids[key] {
            id = known
        } else {
            id = things.count
            things.append(thing)
            ids[key] = id
        }
        return "http://127.0.0.1:\(port)/\(token)/\(id)/\(name)"
    }

    private func list(_ url: URL) -> String { add(.list(url), key: "l|" + url.absoluteString, name: "index.m3u8") }

    private func rewrite(_ text: String, base: URL) throws -> String {
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var out: [String] = []

        if text.contains("#EXT-X-STREAM-INF") {
            for line in lines {
                if line.hasPrefix("#EXT-X-I-FRAME-STREAM-INF") || line.hasPrefix("#EXT-X-SESSION-KEY") { continue }
                if line.hasPrefix("#EXT-X-MEDIA:"), let m = line.firstMatch(of: #/URI="([^"]*)"/#),
                   let url = URL(string: String(m.1), relativeTo: base)?.absoluteURL {
                    out.append(line.replacingCharacters(in: m.1.startIndex..<m.1.endIndex, with: list(url)))
                } else if line.hasPrefix("#") {
                    out.append(line)
                } else if let url = URL(string: line, relativeTo: base)?.absoluteURL {
                    out.append(list(url))
                }
            }
            return out.joined(separator: "\n") + "\n"
        }

        let segments = HLSSegments(text, base: base)
        if segments.isProtected { throw NasError("Video có khoá bản quyền.") }
        let longest = lines.filter { $0.hasPrefix("#EXTINF:") }.compactMap { Double($0.dropFirst(8).prefix { $0 != "," }) }.max() ?? 0
        // Cả phim là một mẩu: tải trọn rồi mới phát thì chờ quá lâu, để VLC mở thẳng.
        if longest > 300 { throw NasError("Mẩu quá dài.") }
        var index = 0
        for line in lines {
            if line.hasPrefix("#EXT-X-KEY:") || line.hasPrefix("#EXT-X-BYTERANGE:") { continue } // app đã giải mã, đã cắt khúc
            if line.hasPrefix("#EXT-X-MAP:") {
                guard index < segments.pieces.count, let start = segments.pieces[index].start else { continue }
                let key = "s|\(start.url.absoluteString)|\(start.range.map { "\($0)" } ?? "")"
                out.append("#EXT-X-MAP:URI=\"" + add(.start(start), key: key, name: "init.mp4") + "\"")
            } else if line.hasPrefix("#") {
                out.append(line)
            } else if URL(string: line, relativeTo: base) != nil, index < segments.pieces.count {
                let piece = segments.pieces[index]
                index += 1
                let own = piece.url.pathExtension.lowercased()
                // Mẩu giả dạng ảnh (.png, .jpg...) thì gọi lại đúng tên là .ts.
                let ext = Self.types[own] != nil ? own : piece.start == nil ? "ts" : "m4s"
                let key = "p|\(piece.url.absoluteString)|\(piece.range.map { "\($0)" } ?? "")|\(piece.sequence)"
                out.append(add(.piece(piece), key: key, name: "s\(piece.sequence)." + ext))
            }
        }
        return out.joined(separator: "\n") + "\n"
    }
}
