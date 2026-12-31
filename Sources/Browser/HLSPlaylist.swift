import Foundation

/// Đọc danh sách HLS để biết chất lượng, độ dài, có khoá bản quyền không. Chuyển từ `HlsGrab.probe`.
struct HLSPlaylist: Equatable, Sendable {
    struct Variant: Equatable, Sendable {
        let url: URL
        /// Luồng tiếng riêng, nếu hình không kèm tiếng.
        let audio: URL?
        let height: Int
        let bandwidth: Int64

        var label: String {
            let quality = height > 0 ? "\(height)p" : "Tự động"
            let rate = String(format: "%.1f", Double(bandwidth) / 1_000_000).replacingOccurrences(of: ".", with: ",")
            return bandwidth > 0 ? "\(quality) · \(rate) Mb/s" : quality
        }
    }

    /// Cao nhất đứng trước; trống nếu link là một chất lượng duy nhất.
    var variants: [Variant] = []
    var seconds: Double = 0
    var isLive = false
    /// Mẩu đầu danh sách không phải mẩu số 0 hay 1.
    var isSliding: Bool { (body.firstMatch(of: #/#EXT-X-MEDIA-SEQUENCE:\s*(\d+)/#).flatMap { Int64($0.1) } ?? 0) > 1 }
    /// Khoá bản quyền (FairPlay, Widevine...): app không phát và không tải.
    var isProtected = false

    /// Luồng phụ đề ghi trong danh sách.
    var subtitles: [WebSubtitle] = []

    private(set) var pieces = 0
    /// Độ dài mẩu dài nhất, giây.
    private(set) var target = 6.0
    private(set) var lastPiece = ""
    /// Máy chủ không đưa cho app, phải dùng bản trang đã nhận.
    private(set) var fromPage = false
    private var body = ""
    private var base: URL?

    /// Tiêu đề và dòng phụ cho bảng "Tìm thấy video".
    var title: String {
        let heights = variants.map(\.height).filter { $0 > 0 }
        let quality = heights.max().map { " · \($0)p" } ?? ""
        return (isLive ? "Trực tiếp" : "HLS") + quality
    }

    var detail: String {
        if isProtected { return "Có khoá bản quyền, app không phát được" }
        if isLive { return "Đang phát trực tiếp" }
        var parts: [String] = []
        if seconds > 0 { parts.append("Dài " + PikPakFile.durationText(Int64(seconds))) }
        if seconds > 0 && seconds < 90 { parts.append("có thể là quảng cáo") }
        let heights = Array(Set(variants.map(\.height).filter { $0 > 0 })).sorted(by: >)
        if heights.count > 1 { parts.append(heights.map { "\($0)p" }.joined(separator: ", ")) }
        return parts.joined(separator: " · ")
    }

    /// `known`: danh sách trang đã nhận được, dùng khi máy chủ không đưa lại cho app (link chỉ dùng một lần...).
    static func read(_ url: URL, headers: [String: String], known: [URL: String] = [:]) async throws -> HLSPlaylist {
        let top = try await fetch(url, headers, known)
        var out = HLSPlaylist()
        out.fromPage = top.fromPage
        out.variants = variants(in: top.text, base: top.base)
        out.subtitles = subtitles(in: top.text, base: top.base)
        if let best = out.variants.first {
            out.isProtected = hasDRM(top.text)
            let inner = try await fetch(best.url, headers, known)
            out.fromPage = out.fromPage || inner.fromPage
            out.readSegments(inner.text, base: inner.base)
        } else {
            out.readSegments(top.text, base: top.base)
        }
        return out
    }

    /// Danh sách không ghi dấu kết thúc: hỏi lại sau ít giây. Không thêm mẩu nào thì là phim trọn, trang chỉ quên ghi.
    static func stillGrowing(_ first: HLSPlaylist, _ url: URL, headers: [String: String], known: [URL: String]) async -> Bool {
        try? await Task.sleep(for: .seconds(min(max(first.target, 4) + 2, 12)))
        var second = try? await read(url, headers: headers, known: known)
        if second == nil {
            try? await Task.sleep(for: .seconds(2))
            second = try? await read(url, headers: headers, known: known)
        }
        // Hỏi không được nữa: danh sách không bắt đầu từ mẩu đầu tiên là kênh trực tiếp, đã bỏ các mẩu cũ.
        guard let second else { return first.isSliding }
        return second.isLive && (second.pieces != first.pieces || second.lastPiece != first.lastPiece)
    }

    /// Bản chép đầy đủ của danh sách mẩu: địa chỉ tuyệt đối, có dấu kết thúc. `nil` khi tiếng nằm ở luồng riêng.
    var complete: String? {
        guard pieces > 0, let base, variants.first?.audio == nil else { return nil }
        var lines = body.split(whereSeparator: \.isNewline).map { raw -> String in
            let line = raw.trimmingCharacters(in: .whitespaces)
            if !line.hasPrefix("#") { return URL(string: line, relativeTo: base)?.absoluteString ?? line }
            guard let m = line.firstMatch(of: #/URI="([^"]*)"/#), let full = URL(string: String(m.1), relativeTo: base) else { return line }
            return line.replacingCharacters(in: m.1.startIndex..<m.1.endIndex, with: full.absoluteString)
        }
        if !body.contains("#EXT-X-ENDLIST") { lines.append("#EXT-X-ENDLIST") }
        return lines.joined(separator: "\n") + "\n"
    }

    static func subtitles(in text: String, base: URL) -> [WebSubtitle] {
        var out: [WebSubtitle] = []
        for raw in text.split(whereSeparator: \.isNewline) where raw.hasPrefix("#EXT-X-MEDIA:") {
            let a = HLSSegments.attributes(String(raw))
            guard a["TYPE"] == "SUBTITLES", a["FORCED"] != "YES", let address = a["URI"], let url = URL(string: address, relativeTo: base)?.absoluteString,
                  !out.contains(where: { $0.url == url }) else { continue }
            out.append(WebSubtitle(url: url, name: a["NAME"] ?? "", language: a["LANGUAGE"] ?? ""))
        }
        return out
    }

    static func variants(in text: String, base: URL) -> [Variant] {
        var out: [Variant] = []
        var pending: (height: Int, bandwidth: Int64, audio: URL?)?
        var sounds: [String: URL] = [:]
        for raw in text.split(whereSeparator: \.isNewline) where raw.hasPrefix("#EXT-X-MEDIA:") {
            let a = HLSSegments.attributes(String(raw))
            guard a["TYPE"] == "AUDIO", let group = a["GROUP-ID"], let address = a["URI"] else { continue }
            if sounds[group] == nil || a["DEFAULT"] == "YES" { sounds[group] = URL(string: address, relativeTo: base)?.absoluteURL }
        }
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#EXT-X-STREAM-INF") {
                let height = line.firstMatch(of: #/RESOLUTION=\d+x(\d+)/#).flatMap { Int($0.1) } ?? 0
                let bandwidth = line.firstMatch(of: #/[:,]BANDWIDTH=(\d+)/#).flatMap { Int64($0.1) } ?? 0
                pending = (height, bandwidth, HLSSegments.attributes(line)["AUDIO"].flatMap { sounds[$0] })
            } else if !line.isEmpty, !line.hasPrefix("#"), let info = pending {
                if let url = URL(string: line, relativeTo: base)?.absoluteURL {
                    out.append(Variant(url: url, audio: info.audio, height: info.height, bandwidth: info.bandwidth))
                }
                pending = nil
            }
        }
        return out.sorted { ($0.height, $0.bandwidth) > ($1.height, $1.bandwidth) }
    }

    private mutating func readSegments(_ text: String, base: URL) {
        body = text
        self.base = base
        isLive = !text.contains("#EXT-X-ENDLIST") && !text.contains("#EXT-X-PLAYLIST-TYPE:VOD")
        isProtected = isProtected || Self.hasDRM(text)
        var longest = 0.0
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#EXTINF:") {
                let length = Double(line.dropFirst(8).prefix { $0 != "," }.trimmingCharacters(in: .whitespaces)) ?? 0
                seconds += length
                longest = max(longest, length)
            } else if !line.isEmpty && !line.hasPrefix("#") {
                pieces += 1
                lastPiece = line
            }
        }
        if longest > 0 { target = longest }
    }

    /// AES-128 thường là khoá mở được như mọi trình phát; SAMPLE-AES và KEYFORMAT riêng là bản quyền.
    private static func hasDRM(_ text: String) -> Bool {
        text.contains("METHOD=SAMPLE-AES") || text.contains("com.apple.streamingkeydelivery")
            || text.contains("urn:uuid:edef8ba9") || text.contains("com.microsoft.playready")
    }

    private static func fetch(_ url: URL, _ headers: [String: String],
                              _ known: [URL: String]) async throws -> (text: String, base: URL, fromPage: Bool) {
        if url.isFileURL { return (try SavedPlaylist.read(url), url, false) }
        func useful(_ text: String) -> Bool { text.contains("#EXTINF") || text.contains("#EXT-X-STREAM-INF") }
        var failure: Error = NasError("không phải danh sách HLS")
        do {
            var request = URLRequest(url: url, timeoutInterval: 15)
            for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
            let (data, response) = try await DownloadNet.session(for: url, headers).data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) else { throw NasError("máy chủ trả lỗi \(status)") }
            let text = String(decoding: data.prefix(4_000_000), as: UTF8.self)
            // Có máy chủ chỉ đưa app một đoạn ngắn: bản trang đã nhận dài hơn thì dùng bản đó.
            func count(_ list: String) -> Int { list.components(separatedBy: "#EXTINF").count }
            if useful(text), known[url].map({ count($0) <= count(text) }) ?? true { return (text, response.url ?? url, false) }
        } catch { failure = error }
        if let text = known[url], useful(text) { return (text, url, true) }
        throw failure
    }
}
