import Foundation

/// Phụ đề có sẵn của trang web: thẻ `<track>`, file .vtt/.srt trang tự tải, hoặc luồng phụ đề trong danh sách HLS.
struct WebSubtitle: Codable, Hashable, Identifiable, Sendable {
    /// Địa chỉ file; phụ đề chỉ nằm trong trang thì là "trang:…", chữ của nó giữ trong `WebSubtitles`.
    let url: String
    var name = ""
    /// "vi", "en"… khi trang có ghi.
    var language = ""

    var id: String { url }

    /// Tên để hiện: "Tiếng Việt", "Tiếng Anh · CC"…
    var title: String {
        let code = String(language.lowercased().prefix { $0.isLetter })
        let known = code.isEmpty || code == "und" ? nil : Locale(identifier: "vi").localizedString(forLanguageCode: code)
        let spoken = known.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? ""
        let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if spoken.isEmpty { return label.isEmpty ? "Phụ đề của trang" : label }
        return label.isEmpty || label.count < 4 || spoken.localizedCaseInsensitiveContains(label) || label.lowercased() == code ? spoken : "\(spoken) · \(label)"
    }

    /// Nhỏ là nên bật trước: tiếng Việt, tiếng Anh, còn lại.
    var rank: Int {
        let words = (language + " " + name).lowercased().folding(options: .diacriticInsensitive, locale: nil)
        if language.lowercased().hasPrefix("vi") || words.contains("viet") { return 0 }
        return language.lowercased().hasPrefix("en") || words.contains("english") ? 1 : 2
    }
}

@MainActor
enum WebSubtitles {
    /// Chữ trang đã nhận, để dùng khi máy chủ không đưa lại cho app. Chỉ giữ trong lúc app mở.
    private static var texts: [String: String] = [:]

    static func remember(_ text: String, for url: String) {
        if texts.count > 60 { texts = [:] }
        texts[url] = text
    }

    /// Địa chỉ giả cho phụ đề chỉ có trong trang.
    static func made(_ text: String) -> String {
        var hash: UInt64 = 5381
        for byte in text.utf8 { hash = hash &* 33 &+ UInt64(byte) }
        return "trang:" + String(hash, radix: 16)
    }

    /// Ảnh xem trước trên thanh tua cũng ghi bằng .vtt, không phải lời thoại.
    static func isSpeech(_ text: String) -> Bool { !text.contains("#xywh=") && text.contains("-->") || text.contains("Dialogue:") }

    static func load(_ one: WebSubtitle, headers: [String: String]) async throws -> Data {
        if let text = texts[one.url] { return Data(text.utf8) }
        guard let url = URL(string: one.url), url.scheme?.hasPrefix("http") == true else { throw NasError("phụ đề này chỉ có lúc trang còn mở, anh mở lại trang nhé") }
        let data = try await fetch(url, headers, home: url)
        guard data.starts(with: Data("#EXTM3U".utf8)) else {
            guard isSpeech(SubtitleFile.decode(data)) else { throw NasError("file này không có lời thoại") }
            return data
        }
        let whole = try await join(String(decoding: data, as: UTF8.self), url, headers)
        remember(whole, for: one.url)
        return Data(whole.utf8)
    }

    /// Cookie lấy theo từng máy chủ, bỏ cái đi kèm phim vì phụ đề và các mẩu hay nằm ở máy chủ khác. Mật khẩu cũng không gửi sang máy khác.
    nonisolated static func headers(_ all: [String: String], for url: URL, home: URL, cookie: String?) -> [String: String] {
        var out = all
        let isHome = url.host?.lowercased() == home.host?.lowercased() && url.scheme == home.scheme && url.port == home.port
        for name in all.keys where name.lowercased() == "cookie" || (!isHome && name.lowercased() == "authorization") { out[name] = nil }
        if let cookie { out["Cookie"] = cookie }
        return out
    }

    private nonisolated static func fetch(_ url: URL, _ given: [String: String], home: URL) async throws -> Data {
        let headers = Self.headers(given, for: url, home: home, cookie: await WebCookies.header(for: url))
        var request = URLRequest(url: url, timeoutInterval: 20)
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        let (data, response) = try await DownloadNet.session(for: url, headers).data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 200
        guard (200..<300).contains(status) else { throw NasError("máy chủ trả lỗi \(status)") }
        guard data.count <= SubtitleFile.maxBytes else { throw NasError("file quá lớn, không phải phụ đề") }
        return data
    }

    /// Phụ đề trong HLS cắt thành nhiều mẩu nhỏ: tải hết rồi ghép, bỏ câu lặp ở chỗ nối.
    private nonisolated static func join(_ list: String, _ base: URL, _ headers: [String: String]) async throws -> String {
        guard !list.contains("METHOD=AES") && !list.contains("METHOD=SAMPLE") else { throw NasError("phụ đề của phim này bị khoá") }
        let pieces = HLSSegments(list, base: base).pieces
        guard !pieces.isEmpty, pieces.count <= 4000 else { throw NasError("danh sách phụ đề trống") }
        // Nhiều mẩu có khi chỉ là từng khúc của một file (`BYTERANGE`): mỗi file tải một lần rồi tự cắt.
        var had = Set<URL>(), got: [URL: Data] = [:], next = 0
        let files = pieces.map(\.url).filter { had.insert($0).inserted }
        try await withThrowingTaskGroup(of: (URL, Data?).self) { group in
            func add() {
                guard next < files.count else { return }
                let file = files[next]
                next += 1
                group.addTask {
                    // Thiếu một mẩu thì mất vài câu, đừng bỏ cả phim.
                    if let data = try? await fetch(file, headers, home: base) { return (file, data) }
                    try Task.checkCancellation()
                    return (file, try? await fetch(file, headers, home: base))
                }
            }
            for _ in 0..<8 { add() }
            for try await (file, data) in group {
                got[file] = data
                add()
            }
        }
        let texts = pieces.map { piece in got[piece.url].flatMap { cut($0, piece.range) }.map { SubtitleFile.decode($0) } }
        guard texts.contains(where: { $0 != nil }) else { throw NasError("máy chủ không đưa phụ đề") }
        return srt(merge(texts.map { $0 ?? "" }, starts: starts(list)))
    }

    nonisolated static func cut(_ data: Data, _ range: ClosedRange<Int64>?) -> Data? {
        guard let range else { return data }
        guard range.lowerBound < data.count else { return nil }
        return Data(data.dropFirst(Int(range.lowerBound)).prefix(range.count))
    }

    /// Mỗi mẩu bắt đầu ở mili giây thứ mấy, cộng từ `#EXTINF` của các mẩu trước.
    nonisolated static func starts(_ list: String) -> [Int64] {
        var out: [Int64] = [], at = 0.0, length = 0.0
        for raw in list.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#EXTINF:") { length = Double(line.dropFirst(8).prefix { $0 != "," }.trimmingCharacters(in: .whitespaces)) ?? 0 }
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            out.append(Int64(at * 1000))
            at += length
            length = 0
        }
        return out
    }

    /// Mỗi mẩu có thể tính giờ riêng, ghi ở `X-TIMESTAMP-MAP`: lấy mẩu đầu làm gốc. Mẩu đầu tải hỏng mà các mẩu sau đều tính giờ
    /// từ đầu mẩu của mình thì suy ra gốc từ `starts`, không thì cả phim bị lệch.
    nonisolated static func merge(_ pieces: [String], starts: [Int64] = []) -> [Cue] {
        let zeros = pieces.map { piece -> Int64? in
            guard let line = piece.split(whereSeparator: \.isNewline).first(where: { $0.hasPrefix("X-TIMESTAMP-MAP") }),
                  let ticks = line.firstMatch(of: #/MPEGTS:(\d+)/#).flatMap({ Int64($0.1) }),
                  let local = line.firstMatch(of: #/LOCAL:([\d:.]+)/#).flatMap({ SubtitleFile.time($0.1) }) else { return nil }
            return ticks / 90 - local
        }
        var first = zeros.lazy.compactMap { $0 }.first
        if starts.count == pieces.count, !pieces.isEmpty, zeros[0] == nil {
            let roots = zeros.indices.compactMap { i in zeros[i].map { $0 - starts[i] } }
            if roots.count > 1, let low = roots.min(), let high = roots.max(), high - low < 2000 { first = roots[0] }
        }
        var seen = Set<Cue>(), out: [Cue] = []
        for (piece, zero) in zip(pieces, zeros) {
            let shift = zero.map { $0 - (first ?? $0) } ?? 0
            for cue in SubtitleFile.parse(piece) {
                let placed = Cue(start: cue.start + shift, end: cue.end + shift, text: cue.text)
                if seen.insert(placed).inserted { out.append(placed) }
            }
        }
        return out.sorted { $0.start < $1.start }
    }

    nonisolated static func srt(_ cues: [Cue]) -> String {
        func time(_ t: Int64) -> String { String(format: "%02d:%02d:%02d,%03d", t / 3_600_000, t / 60_000 % 60, t / 1000 % 60, t % 1000) }
        return cues.enumerated().map { "\($0 + 1)\n\(time($1.start)) --> \(time($1.end))\n\($1.text)\n" }.joined(separator: "\n")
    }

    /// Tải phim về thì cất luôn phụ đề của trang, tên trùng tên phim nên mở phim là tự nhận.
    static func keep(_ all: [WebSubtitle], headers: [String: String], film: String) async -> Int {
        var count = 0
        for one in all.sorted(by: { $0.rank < $1.rank }).prefix(4) {
            guard let data = try? await load(one, headers: headers) else { continue }
            let text = SubtitleFile.decode(data)
            guard !SubtitleFile.parse(text).isEmpty else { continue }
            let tail = one.language.isEmpty ? (one.rank == 0 ? "vi" : one.title) : String(one.language.lowercased().prefix { $0.isLetter })
            let ext = text.contains("[Events]") ? "ass" : text.hasPrefix("WEBVTT") ? "vtt" : "srt"
            if (try? SavedSubtitles.saveBeside(data, film: film, tail: tail, ext: ext)) != nil { count += 1 }
        }
        return count
    }
}
