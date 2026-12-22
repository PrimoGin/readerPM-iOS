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
    /// Khoá bản quyền (FairPlay, Widevine...): app không phát và không tải.
    var isProtected = false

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

    static func read(_ url: URL, headers: [String: String]) async throws -> HLSPlaylist {
        let (text, final) = try await fetch(url, headers)
        guard text.contains("#EXTM3U") || text.contains("#EXTINF") else { throw NasError("không phải danh sách HLS") }
        var out = HLSPlaylist()
        out.variants = variants(in: text, base: final)
        if let best = out.variants.first {
            out.isProtected = hasDRM(text)
            let (inner, _) = try await fetch(best.url, headers)
            out.readSegments(inner)
        } else {
            out.readSegments(text)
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

    private mutating func readSegments(_ text: String) {
        isLive = !text.contains("#EXT-X-ENDLIST") && !text.contains("#EXT-X-PLAYLIST-TYPE:VOD")
        isProtected = isProtected || Self.hasDRM(text)
        for line in text.split(whereSeparator: \.isNewline) where line.hasPrefix("#EXTINF:") {
            seconds += Double(line.dropFirst(8).prefix { $0 != "," }.trimmingCharacters(in: .whitespaces)) ?? 0
        }
    }

    /// AES-128 thường là khoá mở được như mọi trình phát; SAMPLE-AES và KEYFORMAT riêng là bản quyền.
    private static func hasDRM(_ text: String) -> Bool {
        text.contains("METHOD=SAMPLE-AES") || text.contains("com.apple.streamingkeydelivery")
            || text.contains("urn:uuid:edef8ba9") || text.contains("com.microsoft.playready")
    }

    private static func fetch(_ url: URL, _ headers: [String: String]) async throws -> (String, URL) {
        if url.isFileURL { return (try SavedPlaylist.read(url), url) }
        var request = URLRequest(url: url, timeoutInterval: 15)
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw NasError("máy chủ trả lỗi \(status)") }
        return (String(decoding: data.prefix(4_000_000), as: UTF8.self), response.url ?? url)
    }
}
