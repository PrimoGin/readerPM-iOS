import Foundation

/// Tìm và tải phụ đề trên subtitlecat.com. Chuyển từ `SubCat.java`.
enum SubtitleCat {
    struct Result: Identifiable, Hashable, Sendable {
        let title: String
        let page: URL
        let info: String
        /// Tiếng của bản gốc: "ja", "zh"… Trống là chưa rõ.
        var from = ""
        /// Các tiếng có file sẵn; `nil` là chưa đọc trang của bản này.
        var languages: [Language]?
        var id: URL { page }

        init(title: String, page: URL, info: String, from: String = "") {
            (self.title, self.page, self.info, self.from) = (title, page, info, from)
        }

        /// Bản này kèm các tiếng vừa đọc được.
        init(_ other: Result, _ languages: [Language]) {
            self = other
            self.languages = languages
        }

        var hasVietnamese: Bool { languages?.contains { $0.code == "vi" } ?? false }

        /// Số của trang, để hai bản cùng tên không đè file của nhau.
        var number: String { page.pathComponents.drop { $0 != "subs" }.dropFirst().first ?? "" }

        /// Bản nên lấy để dịch: tiếng gốc của phụ đề, không có thì Nhật, Trung, Anh, không nữa thì bản đầu tiên.
        var source: Language? {
            let all = (languages ?? []).filter { $0.code != "vi" }
            for code in [from, "ja", "zh", "en"] where !code.isEmpty {
                if let one = all.first(where: { $0.code == code }) ?? all.first(where: { $0.code.hasPrefix(code + "-") }) { return one }
            }
            return all.first
        }

        /// Chỗ đứng với phim Nhật: bản viết từ tiếng Nhật dịch sát nhất, rồi Trung, tiếng khác, Anh cuối.
        var place: Int { ["ja": 0, "zh": 1, "en": 3][from] ?? 2 }
    }

    struct Language: Identifiable, Hashable, Sendable {
        let code: String
        let label: String
        let file: URL
        var id: String { code }
    }

    private static let host = URL(string: "https://www.subtitlecat.com/")!
    private static let userAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    static func search(_ text: String) async throws -> [Result] {
        guard let url = URL(string: "index.php?search=" + NasPath.escape(text), relativeTo: host) else { return [] }
        let html = String(decoding: try await fetch(url), as: UTF8.self)
        let found = results(in: html)
        // Trang nói có mà không đọc ra bản nào: trang vừa đổi cách ghi, khác hẳn với "chưa có phụ đề".
        if found.isEmpty, let m = html.firstMatch(of: #/(?i)([1-9][\d,.]*)\s+subtitles?\s+found/#) {
            throw NasError("SubtitleCat có \(m.1) bản nhưng app không đọc được danh sách.")
        }
        return found
    }

    /// Phim có mã Nhật: Nhật, Trung, tiếng khác, Anh cuối (Sơn chốt 28/12). Cùng tiếng thì giữ thứ tự của trang.
    static func fromJapaneseFirst(_ results: [Result]) -> [Result] {
        results.enumerated().sorted { ($0.element.place, $0.offset) < ($1.element.place, $1.offset) }.map(\.element)
    }

    /// Đọc trước trang của tám bản đầu, để biết bản nào có tiếng Việt. Trang nào chậm thì bỏ qua.
    /// Phim không có mã Nhật thì đưa bản có tiếng Việt lên trên.
    static func withLanguages(_ results: [Result], japanese: Bool) async -> [Result] {
        let read = await withTaskGroup(of: (URL, [Language]?).self) { group in
            for one in results.prefix(8) {
                group.addTask {
                    let work = Task { try? await languages(of: one) }
                    let clock = Task { try? await Task.sleep(for: .seconds(12)); work.cancel() }
                    defer { clock.cancel() }
                    return (one.page, await work.value)
                }
            }
            var out: [URL: [Language]] = [:]
            for await (page, list) in group { if let list { out[page] = list } }
            return out
        }
        let all = results.map { one in
            var one = one
            if let list = read[one.page] { one.languages = list }
            return one
        }
        return japanese ? all : all.filter(\.hasVietnamese) + all.filter { !$0.hasVietnamese }
    }

    private static func code(of name: String) -> String {
        let n = name.lowercased()
        return [("japan", "ja"), ("chin", "zh"), ("kor", "ko"), ("eng", "en")].first { n.hasPrefix($0.0) }?.1 ?? ""
    }

    static func results(in html: String) -> [Result] {
        var out: [Result] = []
        var seen = Set<URL>()
        // Mỗi kết quả là một dòng bảng: tên phim kèm link, rồi tới tiếng gốc, lượt tải, số ngôn ngữ.
        for row in html.components(separatedBy: "<tr").dropFirst() {
            guard let link = row.firstMatch(
                of: #/(?is)<a\s[^>]*?href\s*=\s*["']([^"']*subs/[^"']*\.html)["'][^>]*>(.*?)</a>/#),
                let page = address(String(link.1)), seen.insert(page).inserted else { continue }
            let title = plain(String(link.2))
            let all = plain("<tr" + row)
            var info: [String] = []
            var from = ""
            if let m = all.firstMatch(of: #/translated from ([A-Za-z ()]+?)\)/#) {
                from = code(of: String(m.1))
                info.append("từ " + (from.isEmpty ? String(m.1) : from == "zh" ? "tiếng Trung" : label(from).lowercased()))
            }
            if let m = all.firstMatch(of: #/(\d+) downloads/#) { info.append("\(m.1) lượt tải") }
            if let m = all.firstMatch(of: #/(\d+) languages/#) { info.append("\(m.1) ngôn ngữ") }
            if !title.isEmpty { out.append(Result(title: title, page: page, info: info.joined(separator: " · "), from: from)) }
        }
        return out
    }

    /// Các tiếng có sẵn file .srt; Việt, Anh, Trung, Nhật, Hàn lên đầu.
    static func languages(of result: Result) async throws -> [Language] {
        languages(in: String(decoding: try await fetch(result.page), as: UTF8.self))
    }

    static func languages(in html: String) -> [Language] {
        var out: [Language] = []
        for m in html.matches(of: #/(?i)href\s*=\s*["']([^"']+\.srt)["']/#) {
            let raw = String(m.1)
            guard let file = address(raw) else { continue }
            let code = raw.firstMatch(of: #/-([a-z]{2,3}(?:-(?:[A-Z]{2}|[A-Z][a-z]{3}|\d{3}))?)\.srt$/#)
                .map { String($0.1).lowercased() } ?? "?"
            if !out.contains(where: { $0.code == code }) {
                out.append(Language(code: code, label: label(code), file: file))
            }
        }
        let order = ["vi", "en", "zh-cn", "zh", "zh-tw", "ja", "ko", "th"]
        func rank(_ l: Language) -> Int { order.firstIndex(of: l.code) ?? order.count }
        return out.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
    }

    static func download(_ language: Language) async throws -> Data {
        let data = try await fetch(language.file)
        guard data.count <= SubtitleFile.maxBytes else { throw NasError("File quá lớn, không phải phụ đề.") }
        let head = String(decoding: data.prefix(400), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if head.hasPrefix("<") { throw NasError("SubtitleCat không trả file phụ đề, anh thử bản khác nhé.") }
        return data
    }

    // MARK: -

    private static func fetch(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url, timeoutInterval: 25)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(host.absoluteString, forHTTPHeaderField: "Referer")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw NasError("SubtitleCat trả lỗi \(status).") }
        return data
    }

    /// Link trong trang có khi đầy đủ, có khi chỉ "subs/12/Tên phim.html" với dấu cách chưa mã hoá.
    private static func address(_ raw: String) -> URL? {
        let clean = entities(raw).replacingOccurrences(of: " ", with: "%20")
        return URL(string: clean, relativeTo: host)?.absoluteURL
    }

    private static func plain(_ html: String) -> String {
        entities(html.replacing(#/<[^>]*>/#, with: " ")).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func entities(_ text: String) -> String {
        text.replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&#039;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    private static func label(_ code: String) -> String {
        switch code {
        case "vi": return "Tiếng Việt"
        case "zh", "zh-cn": return "Tiếng Trung (giản thể)"
        case "zh-tw": return "Tiếng Trung (phồn thể)"
        case "?": return "Chưa rõ tiếng gì"
        default: return Locale(identifier: "vi").localizedString(forIdentifier: code) ?? code
        }
    }

    /// Chữ điền sẵn vào ô tìm: mã phim, không có mã thì tên file đã dọn.
    static func words(for name: String) -> String { MovieCode.known(name) ?? query(for: name) }

    /// Từ khoá gợi ý lấy từ tên file: bỏ đuôi, độ phân giải, tên nhóm phát hành.
    static func query(for name: String) -> String {
        var n = (name as NSString).deletingPathExtension
        if let at = n.lastIndex(of: "@"), n.index(after: at) < n.endIndex { n = String(n[n.index(after: at)...]) }
        n = n.replacing(#/\[[^\]]*\]/#, with: " ").replacing(#/[._]+/#, with: " ")
        if let m = n.firstMatch(of: #/(?i)\b(?:\d{3,4}p|4k|uhd|web[- ]?dl|webrip|blu-?ray|bdrip|brrip|hdtv|x26[45]|h ?26[45]|hevc)\b/#) {
            let front = n[..<m.range.lowerBound]
            if front.contains(where: \.isLetter) { n = String(front) }
        }
        return n.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " -([{"))
    }
}
