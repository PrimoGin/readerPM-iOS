import Foundation
import Observation
import UIKit

/// Thông tin một phim tra theo mã.
struct MovieInfo: Codable, Equatable, Sendable {
    var code = ""
    var title = ""
    var original = ""
    var vietnamese = ""
    var plot = ""
    var cover = ""
    var date = ""
    var minutes = 0
    var maker = ""
    var series = ""
    var director = ""
    var tags: [String] = []
    var actors: [String] = []
    var source = ""

    var name: String { [vietnamese, title, original].first { !$0.isEmpty } ?? code }
}

/// Tra thông tin phim theo mã: r18.dev trước, JavBus dự phòng, dịch sang tiếng Việt, giữ trên máy. Cùng nguồn với readerPM.
@MainActor
@Observable
final class MovieLibrary {
    static let shared = MovieLibrary()

    /// Hiện ảnh bìa và tên phim ngay trong danh sách. Tắt sẵn: bật lên thì app gửi mã phim tới các trang tra cứu.
    var showsInLists = UserDefaults.standard.bool(forKey: "movies.lists") {
        didSet { UserDefaults.standard.set(showsInLists, forKey: "movies.lists") }
    }

    private(set) var known: [String: MovieInfo] = [:]
    private(set) var covers: [String: UIImage] = [:]

    /// Mã không nguồn nào có; giữ lại một ngày mới tra lại, và liệt kê trong Cài đặt.
    struct Missing: Codable, Equatable {
        var at: Date
        var film: String
    }

    private(set) var missing: [String: Missing] = [:]
    private static let missingFile = home.appending(path: "khong-co.list")
    @ObservationIgnored private var working: [String: Task<MovieInfo?, Error>] = [:]
    /// Ảnh bìa đang giữ trong bộ nhớ, mới dùng nhất đứng cuối.
    @ObservationIgnored private var recent: [String] = []
    @ObservationIgnored private let gate = Gate(3)

    nonisolated static let home = URL.applicationSupportDirectory.appending(path: "movies")

    private init() {
        missing = (try? Data(contentsOf: Self.missingFile)).flatMap { try? JSONDecoder().decode([String: Missing].self, from: $0) } ?? [:]
    }

    private func setMissing(_ code: String, _ now: Missing?) {
        guard missing[code] != now else { return }
        missing[code] = now
        if missing.count > 300, let oldest = missing.min(by: { $0.value.at < $1.value.at })?.key { missing[oldest] = nil }
        try? FileManager.default.createDirectory(at: Self.home, withIntermediateDirectories: true)
        try? JSONEncoder().encode(missing).write(to: Self.missingFile, options: .atomic)
    }

    /// Bỏ một mã khỏi danh sách không tìm thấy.
    func forgetMissing(_ code: String) { setMissing(code, nil) }

    private nonisolated static func file(_ code: String, _ ext: String) -> URL {
        home.appending(path: String(code.map { $0.isLetter || $0.isNumber || $0 == "-" ? $0 : "_" }) + "." + ext)
    }

    /// `nil` là không nguồn nào có. `film` là tên file, để danh sách không tìm thấy ghi được là phim nào.
    @discardableResult
    func load(_ code: String, film: String = "", again: Bool = false) async throws -> MovieInfo? {
        if !again {
            if let had = known[code] {
                await loadCover(had)
                return had
            }
            if let had = (try? Data(contentsOf: Self.file(code, "json"))).flatMap({ try? JSONDecoder().decode(MovieInfo.self, from: $0) }) {
                known[code] = had
                await loadCover(had)
                return had
            }
            if let when = missing[code], Date().timeIntervalSince(when.at) < 86_400 { return nil }
        }
        if let task = working[code] { return try await task.value }
        let gate = gate
        let task = Task.detached {
            await gate.enter()
            defer { Task { await gate.leave() } }
            return try await MovieSources.find(code)
        }
        working[code] = task
        defer { working[code] = nil }
        guard let info = try await task.value else {
            setMissing(code, Missing(at: Date(), film: film.isEmpty ? missing[code]?.film ?? "" : film))
            return known[code]
        }
        known[code] = info
        setMissing(code, nil)
        try? FileManager.default.createDirectory(at: Self.home, withIntermediateDirectories: true)
        try? JSONEncoder().encode(info).write(to: Self.file(code, "json"), options: .atomic)
        await loadCover(info)
        return info
    }

    private func loadCover(_ info: MovieInfo) async {
        if covers[info.code] != nil || info.cover.isEmpty { return }
        let place = Self.file(info.code, "jpg"), address = info.cover
        let image = await Task.detached { () -> UIImage? in
            if let saved = UIImage(contentsOfFile: place.path) { return saved.preparingForDisplay() }
            guard let data = try? await MovieSources.get(address), let made = UIImage(data: data) else { return nil }
            try? data.write(to: place, options: .atomic)
            return made.preparingForDisplay()
        }.value
        guard let image else { return }
        covers[info.code] = image
        recent.removeAll { $0 == info.code }
        recent.append(info.code)
        while recent.count > 60 { covers[recent.removeFirst()] = nil }
    }

    func clear() {
        known = [:]
        covers = [:]
        missing = [:]
        recent = []
        try? FileManager.default.removeItem(at: Self.home)
    }

    /// Cho vài lượt tra cùng lúc, khỏi dồn dập vào một trang.
    private actor Gate {
        private var free: Int
        private var line: [CheckedContinuation<Void, Never>] = []
        init(_ free: Int) { self.free = free }

        func enter() async {
            if free > 0 { free -= 1 } else { await withCheckedContinuation { line.append($0) } }
        }

        func leave() {
            if line.isEmpty { free += 1 } else { line.removeFirst().resume() }
        }
    }
}

/// Hai trang tra cứu và phần dịch. Đi qua đường mạng của trình duyệt vì nhà mạng hay chặn.
enum MovieSources {
    private struct NotFound: Error {}
    private struct Blocked: LocalizedError {
        let status: Int
        var errorDescription: String? { "Trang tra cứu đang chặn vì hỏi nhiều quá (\(status)), anh thử lại sau." }
    }

    static func find(_ code: String) async throws -> MovieInfo? {
        var problem: Error?
        var info: MovieInfo?
        do { info = try await database(code) } catch is NotFound {} catch { problem = error }
        if info == nil || info?.cover.isEmpty == true {
            do {
                let second = try await page(code)
                if let first = info { info = merge(first, second) } else { info = second }
            } catch is NotFound {
                // Trang đầu chặn hẳn mạng này (403) mà trang sau trả lời rõ là không có: tin trang sau.
                if (problem as? Blocked)?.status == 403 { problem = nil }
            } catch { problem = problem ?? error }
        }
        guard var found = info else {
            if let problem { throw problem }
            return nil
        }
        found.code = code
        return Options.translatesMovieInfo ? (try? await translate(found)) ?? found : found
    }

    /// Chỉ các mã này mới là trang không có phim.
    static func isAbsent(_ status: Int) -> Bool { status == 404 || status == 410 }

    static func get(_ address: String) async throws -> Data {
        guard let url = URL(string: address), url.scheme?.hasPrefix("http") == true else { throw URLError(.badURL) }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1",
                         forHTTPHeaderField: "User-Agent")
        request.setValue("en-US,en;q=0.9,ja;q=0.8", forHTTPHeaderField: "Accept-Language")
        request.setValue("existmag=all; age=verified; dv=1", forHTTPHeaderField: "Cookie")
        if let scheme = url.scheme, let host = url.host { request.setValue("\(scheme)://\(host)/", forHTTPHeaderField: "Referer") }
        let (data, response) = try await WebTunnel.shared.session().data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if isAbsent(status) { throw NotFound() }
        // 403, 429 là trang đang chặn, không phải không có phim: báo lỗi để lần sau tra lại, đừng nhớ là "không có".
        if status == 403 || status == 429 { throw Blocked(status: status) }
        guard status == 200 else { throw NasError("Trang tra cứu trả lỗi \(status).") }
        return data
    }

    private static func json(_ address: String) async throws -> JSONMap {
        guard let map = try JSONSerialization.jsonObject(with: try await get(address)) as? JSONMap else { throw NotFound() }
        return map
    }

    private static func database(_ code: String) async throws -> MovieInfo {
        if code.hasPrefix("FC2-") { throw NotFound() }
        let root = "https://r18.dev/videos/vod/movies/detail/-/"
        var id = MovieCode.contentId(code)
        do {
            let found = try await json(root + "dvd_id=" + NasPath.escape(code) + "/json").text("content_id")
            if !found.isEmpty { id = found }
        } catch is NotFound {}
        let o = try await json(root + "combined=" + NasPath.escape(id) + "/json")
        func pick(_ a: String, _ b: String) -> String { o.text(a).isEmpty ? o.text(b) : o.text(a) }
        var m = MovieInfo()
        m.source = "r18.dev"
        m.title = pick("title_en", "title")
        m.original = o.text("title_ja")
        m.plot = o.text("comment_en")
        m.cover = o.text("jacket_full_url").replacingOccurrences(of: "ps.jpg", with: "pl.jpg")
        m.date = String(o.text("release_date").prefix(10))
        m.minutes = Int(o.number("runtime_mins"))
        m.maker = pick("maker_name_en", "maker_name_ja")
        m.series = pick("series_name_en", "series_name_ja")
        m.director = o.list("directors").first.map { $0.text("name_romaji").isEmpty ? $0.text("name_kanji") : $0.text("name_romaji") } ?? ""
        m.tags = o.list("categories").map { $0.text("name_en").isEmpty ? $0.text("name_ja") : $0.text("name_en") }.filter { !$0.isEmpty }
        m.actors = o.list("actresses").map { $0.text("name_romaji").isEmpty ? $0.text("name_kanji") : $0.text("name_romaji") }.filter { !$0.isEmpty }
        if m.cover.isEmpty && m.title.isEmpty && m.original.isEmpty { throw NotFound() }
        return m
    }

    private static func page(_ code: String) async throws -> MovieInfo {
        if code.hasPrefix("FC2-") { throw NotFound() }
        let root = "https://" + Options.javBusHost
        let html = String(decoding: try await get(root + "/en/" + NasPath.escape(code)), as: UTF8.self)
        guard let m = read(html, code: code, root: root) else { throw NotFound() }
        return m
    }

    /// Đọc trang JavBus.
    static func read(_ html: String, code: String, root: String) -> MovieInfo? {
        guard let head = html.firstMatch(of: #/<h3>([\s\S]*?)<\/h3>/#) else { return nil }
        var m = MovieInfo()
        m.source = "JavBus"
        m.original = plain(String(head.1))
        if m.original.uppercased().hasPrefix(code.uppercased()) {
            m.original = String(m.original.dropFirst(code.count)).trimmingCharacters(in: .whitespaces)
        }
        if let big = html.firstMatch(of: #/class="bigImage"[^>]*href="([^"]+)"/#) ?? html.firstMatch(of: #/href="([^"]+)"[^>]*class="bigImage"/#) {
            m.cover = URL(string: String(big.1), relativeTo: URL(string: root))?.absoluteString ?? ""
        }
        for row in html.matches(of: #/<p[^>]*>\s*<span class="header">([\s\S]*?)<\/span>([\s\S]*?)<\/p>/#) {
            let name = plain(String(row.1)).lowercased(), value = plain(String(row.2))
            if name.hasPrefix("release") { m.date = value }
            if name.hasPrefix("length") { m.minutes = Int(value.prefix { $0.isNumber }) ?? 0 }
            if name.hasPrefix("director") { m.director = value }
            if name.hasPrefix("studio") { m.maker = value }
            if name.hasPrefix("series") { m.series = value }
        }
        m.tags = html.matches(of: #/<span class="genre"><label>[\s\S]*?<a[^>]*>([^<]+)<\/a>/#).map { plain(String($0.1)) }
        m.actors = html.matches(of: #/<div class="star-name"><a[^>]*>([^<]+)<\/a>/#).map { plain(String($0.1)) }
        return m.cover.isEmpty && m.original.isEmpty ? nil : m
    }

    private static func plain(_ html: String) -> String {
        var t = html.replacing(#/<[^>]+>/#, with: "")
        for (code, text) in [("&amp;", "&"), ("&quot;", "\""), ("&#39;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " ")] {
            t = t.replacingOccurrences(of: code, with: text)
        }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func merge(_ a: MovieInfo, _ b: MovieInfo) -> MovieInfo {
        var m = a
        if m.cover.isEmpty { m.cover = b.cover }
        if m.original.isEmpty { m.original = b.original }
        if m.date.isEmpty { m.date = b.date }
        if m.minutes == 0 { m.minutes = b.minutes }
        if m.maker.isEmpty { m.maker = b.maker }
        if m.series.isEmpty { m.series = b.series }
        if m.director.isEmpty { m.director = b.director }
        if m.tags.isEmpty { m.tags = b.tags }
        if m.actors.isEmpty { m.actors = b.actors }
        return m
    }

    /// Dịch tên, thể loại và nội dung trong một lần, mỗi thứ một dòng.
    private static func translate(_ info: MovieInfo) async throws -> MovieInfo {
        var m = info
        let title = m.original.isEmpty ? m.title : m.original
        let lines = ([title] + m.tags + (m.plot.isEmpty ? [] : [m.plot])).map { $0.replacingOccurrences(of: "\n", with: " ") }
        guard lines.contains(where: { !$0.isEmpty }) else { return m }
        let address = "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=vi&dt=t&q=" + NasPath.escape(lines.joined(separator: "\n"))
        guard let root = try JSONSerialization.jsonObject(with: try await get(address)) as? [Any], let parts = root.first as? [[Any]] else { return m }
        let out = parts.compactMap { $0.first as? String }.joined().components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        guard out.count == lines.count else { return m }
        m.vietnamese = out[0]
        m.tags = Array(out[1..<(1 + m.tags.count)]).map { $0.prefix(1).uppercased() + $0.dropFirst() }
        if !m.plot.isEmpty, let last = out.last { m.plot = last }
        return m
    }
}
