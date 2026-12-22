#if DEBUG
import AVFoundation
import CryptoKit
import SwiftUI
import VLCKitSPM
import WebKit

/// Bài tự thử trên iPhone giả lập (.github/workflows/thu.yml), không có trong bản cài. Kết quả ghi vào Documents/selftest.txt.
struct SelfTestView: View {
    @State private var log = ""

    var body: some View {
        ScrollView { Text(log).font(.footnote.monospaced()).frame(maxWidth: .infinity, alignment: .leading) }
            .task { await SelfTest { log += $0 + "\n" }.run() }
    }
}

/// Máy giả ở research/may-gia.
enum SelfTestData {
    static let ftp: NasServer = {
        var s = NasServer(id: "thu-ftp", name: "NAS thử", kind: .ftp, lan: "127.0.0.1", port: 2121, user: "son", password: "mat khau&1")
        s.qbPort = 18080
        s.qbUser = "admin"
        s.qbPassword = "a&b=c+d"
        return s
    }()
    static let dav = NasServer(id: "thu-dav", name: "NAS thử", kind: .webdav, lan: "127.0.0.1", port: 8081, user: "son", password: "mat khau&1")
}

@MainActor
private final class SelfTest {
    private let show: (String) -> Void
    private var text = ""

    init(_ show: @escaping (String) -> Void) { self.show = show }

    private struct Wrong: LocalizedError {
        let text: String
        var errorDescription: String? { text }
    }

    private func write(_ line: String) {
        text += line + "\n"
        show(line)
        try? text.write(to: URL.documentsDirectory.appending(path: "selftest.txt"), atomically: true, encoding: .utf8)
    }

    private func test(_ name: String, seconds: Double = 60, _ work: @escaping @MainActor () async throws -> String) async {
        let start = Date()
        write("... " + name)
        let answer: String
        do {
            let note = try await withThrowingTaskGroup(of: String.self) { group in
                group.addTask { try await work() }
                group.addTask {
                    try await Task.sleep(for: .seconds(seconds))
                    throw Wrong(text: "quá \(Int(seconds)) giây")
                }
                defer { group.cancelAll() }
                return try await group.next() ?? ""
            }
            answer = "ĐẠT  \(name): \(note)"
        } catch {
            answer = "HỎNG \(name): \((error as? LocalizedError)?.errorDescription ?? "\(error)")"
        }
        write(answer + String(format: " (%.1f giây)", Date().timeIntervalSince(start)))
    }

    private func get(_ address: String) async throws -> (Data, Int) {
        guard let url = URL(string: address) else { throw Wrong(text: "link hỏng") }
        let (data, response) = try await WebTunnel.shared.session().data(for: URLRequest(url: url, timeoutInterval: 20))
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    private func through(_ setting: WebTunnel.Setting, _ address: String) async throws -> String {
        WebTunnel.shared.change(setting)
        await WebTunnel.shared.apply()
        let before = WebTunnel.shared.served
        let (data, status) = try await get(address)
        guard status == 200, !data.isEmpty else { throw Wrong(text: "mã \(status)") }
        guard WebTunnel.shared.served > before else { throw Wrong(text: "không đi qua proxy") }
        return "\(data.count) byte"
    }

    private static let samples = "https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_4x3/gear1/"

    func run() async {
        write("bắt đầu")
        let old = WebTunnel.shared.setting
        for cut in ClientHello.Cut.allCases {
            await test("tách gói \(cut.rawValue)") {
                try await self.through(.init(cuts: true, cut: cut, rescues: false), "https://www.cloudflare.com/cdn-cgi/trace")
            }
        }
        for dns in SecureDNS.all {
            await test("DNS \(dns.id)", seconds: 40) {
                try await self.through(.init(cuts: true, dns: dns.id, rescues: false), "https://example.com/")
            }
        }
        await test("DNS đã chọn thật sự được dùng") {
            let page = "https://doubleclick.net/"
            _ = try await self.through(.init(cuts: true, dns: "cloudflare", rescues: false), "https://www.google.com/robots.txt")
            WebTunnel.shared.change(.init(cuts: true, dns: "adguard", rescues: false))
            let blocked = (try? await self.get(page)) == nil
            WebTunnel.shared.change(.init(cuts: true, dns: "cloudflare", rescues: false))
            let opened = (try? await self.get(page)) != nil
            guard blocked, opened else { throw Wrong(text: "AdGuard chặn: \(blocked), Cloudflare mở: \(opened)") }
            return "AdGuard chặn trang quảng cáo, Cloudflare thì mở"
        }
        await test("tên miền không có thật thì báo lỗi") {
            do {
                _ = try await self.through(.init(), "https://khong-co-that.invalid/")
            } catch let error as URLError { return errorText(error) ?? "mã \(error.code.rawValue)" }
            throw Wrong(text: "vẫn trả lời")
        }
        WebTunnel.shared.change(.init())
        await test("trình duyệt đi qua proxy") { try await self.browser() }
        await test("bộ lọc quảng cáo", seconds: 240) {
            let blocker = AdBlocker()
            await blocker.prepare()
            guard !blocker.rules.isEmpty else { throw Wrong(text: "không có bộ lọc nào") }
            return "\(blocker.rules.count) bộ"
        }
        await test("tải file nhiều khúc") { try await self.bigFile() }
        await test("HLS ra MP4", seconds: 120) { try await self.hls(disguised: false) }
        await test("HLS giấu trong ảnh ra MP4", seconds: 120) { try await self.hls(disguised: true) }
        await test("xem ngay HLS giấu trong ảnh", seconds: 90) { try await self.watch() }
        await test("điều khiển trình phát của trang", seconds: 120) { try await self.pageFilm() }
        await test("mã phim trong tên file") {
            let cases: [(String, String?)] = [
                ("trang.com@ABC-123.mp4", "ABC-123"), ("abc00123 1080p x265.mkv", "ABC-123"), ("1abc00045.mp4", "ABC-045"), ("FC2 PPV 1234567.mp4", "FC2-PPV-1234567"),
                ("Tập 12 1080p WEB-DL.mkv", nil), ("tap 05.mp4", nil), ("ABC 123 FHD.mp4", "ABC-123"), ("abc-123.mp4", "ABC-123"), ("Phim hay 2024 HEVC.mp4", nil), ("[Nhom] ABCD-1234-C.mp4", "ABCD-1234"),
            ]
            for (name, code) in cases where MovieCode.find(name) != code { throw Wrong(text: "\(name) ra \(MovieCode.find(name) ?? "không có")") }
            return "\(cases.count) tên"
        }
        await test("đọc trang thông tin phim") {
            let html = #"<h3>ABC-123 Tên gốc &amp; phụ</h3><a class="bigImage" href="/pics/b.jpg"><img></a><p><span class="header">Release Date:</span> 2024-05-06</p><p><span class="header">Length:</span> 120min</p><p><span class="header">Studio:</span> <a href="x">Hãng A</a></p><span class="genre"><label><input type="checkbox"><a href="g">Drama</a></label></span><div class="star-name"><a href="s">Tên B</a></div>"#
            guard let m = MovieSources.read(html, code: "ABC-123", root: "https://x.y"), m.original == "Tên gốc & phụ", m.cover == "https://x.y/pics/b.jpg",
                  m.date == "2024-05-06", m.minutes == 120, m.maker == "Hãng A", m.tags == ["Drama"], m.actors == ["Tên B"] else { throw Wrong(text: "đọc sai") }
            return "đúng các mục"
        }
        await test("tra thông tin phim thật", seconds: 60) {
            guard let m = try await MovieSources.find("IPZZ-991") else { throw Wrong(text: "không nguồn nào có") }
            return "nguồn \(m.source), có tên: \(!m.name.isEmpty), có ảnh: \(!m.cover.isEmpty), đã dịch: \(!m.vietnamese.isEmpty)"
        }
        await test("quy tắc chặn riêng", seconds: 30) {
            let blocker = AdBlocker()
            await blocker.setOwn("||quangcao.example^\ntrang.vn##div.ads-box.big\ntrang.vn###khung\n! ghi chú")
            guard blocker.ownError == nil, blocker.rules.count == 1, blocker.ownCount == 3, blocker.ownCount(on: "trang.vn") == 2 else {
                throw Wrong(text: "\(blocker.ownError ?? "") \(blocker.rules.count) \(blocker.ownCount)")
            }
            await blocker.setOwn("")
            return "3 quy tắc"
        }
        await test("phát thẳng file gốc") {
            let spot = URL.temporaryDirectory.appending(path: "phim ngoài.mp4")
            try Data(count: 1000).write(to: spot)
            let before = try await LocalFiles.list("").count
            guard let link = try LinkedFiles.shared.add(spot) else { throw Wrong(text: "không nhớ được") }
            let model = Catalog(pikpak: PikPakModel(), nas: NasModel())
            let play = try await model.links(for: LinkedFiles.shared.item(for: link))
            guard play.first?.url.resolvingSymlinksInPath() == spot.resolvingSymlinksInPath(), try await LocalFiles.list("").count == before else { throw Wrong(text: "mở nhầm chỗ hoặc có chép") }
            let inside = LocalFiles.url("trong.mp4")
            try Data(count: 10).write(to: inside)
            defer { try? FileManager.default.removeItem(at: inside) }
            guard try LinkedFiles.shared.add(inside) == nil else { throw Wrong(text: "file trong app cũng bị nhớ") }
            return "đúng file gốc, không chép"
        }
        await test("đổi .ts cũ sang MP4", seconds: 60) {
            var film = Data()
            for i in 0..<3 { film += try await self.get(Self.samples + "fileSequence\(i).ts").0 }
            try film.write(to: LocalFiles.url("cũ.ts"))
            TSConverter.shared.convert("cũ.ts", keepsOld: false) {}
            while TSConverter.shared.working != nil { try await Task.sleep(for: .milliseconds(200)) }
            let names = try await LocalFiles.list("").map(\.name)
            guard names.contains("cũ.mp4"), !names.contains("cũ.ts") else { throw Wrong(text: names.joined(separator: ", ")) }
            return TSConverter.shared.message ?? ""
        }
        for server in [SelfTestData.ftp, SelfTestData.dav] {
            await test("NAS \(server.kind.rawValue): xem thư mục, tải, tìm", seconds: 60) { try await self.nas(server) }
        }
        await test("qBittorrent", seconds: 30) {
            let model = NasModel()
            let client = try model.qbittorrent(SelfTestData.ftp)
            guard try await client.version() == "v4.6.7" else { throw Wrong(text: "sai phiên bản") }
            try await client.add("magnet:?xt=urn:btih:abc&dn=thử")
            try await client.stop("a1")
            let list = try await client.list()
            guard list.count == 3, list.first(where: { $0.id == "a1" })?.isStopped == true, list.first?.name.contains("dn=thử") == true else { throw Wrong(text: "\(list.map(\.status))") }
            try await client.start("a1")
            try await client.remove("c3", files: false)
            var wrong = SelfTestData.ftp
            wrong.qbPassword = "sai"
            do { _ = try await model.testQBittorrent(wrong) } catch let error as NasError where error.text.contains("Sai tên") {
                return try await client.list().map(\.status).joined(separator: " | ")
            }
            throw Wrong(text: "mật khẩu sai mà vẫn vào")
        }
        await test("đo tốc độ") {
            let meter = ByteMeter()
            guard let url = URL(string: "https://speed.cloudflare.com/__down?bytes=50000000") else { return "" }
            let pull = Task { try await meter.download(URLRequest(url: url), lines: 4) }
            try await Task.sleep(for: .seconds(3))
            pull.cancel()
            guard meter.total > 1_000_000 else { throw Wrong(text: "\(meter.total) byte") }
            return "\(meter.total / 1_000_000 * 8 / 3) Mb/s"
        }
        let library = URL.libraryDirectory
        for case let name as String in FileManager.default.enumerator(atPath: library.path) ?? .init() where name.lowercased().contains("webkit") && name.split(separator: "/").count < 5 {
            write("thư mục web: " + name)
        }
        write("cửa sổ nhỏ trên máy này: \(FloatingWindow.isSupported)")
        await test("yt-dlp bật được", seconds: 90) { try await YtDlp.shared.version() }
        await test("yt-dlp đọc archive.org", seconds: 120) {
            let films = try await YtDlp.shared.extract("https://archive.org/details/BigBuckBunny_124", referer: "", cookies: "")
            guard let best = films.first?.choices.first else { throw Wrong(text: "không thấy phim") }
            return "\(films.count) phim, \(best.label), \(best.url.prefix(60))"
        }
        await test("yt-dlp báo trang lạ", seconds: 60) {
            do {
                _ = try await YtDlp.shared.extract("https://example.com/", referer: "", cookies: "")
            } catch let error as NasError { return error.text }
            throw Wrong(text: "không báo lỗi")
        }
        await test("yt-dlp cập nhật", seconds: 90) { try await YtDlp.shared.update() ?? "đang mới nhất" }
        old.save()
        write("XONG")
    }

    private func nas(_ server: NasServer) async throws -> String {
        let connection = NasConnection(server)
        guard let folder = try await connection.list("").first(where: { $0.name == "Phim bộ" }), folder.isFolder else { throw Wrong(text: "không thấy thư mục") }
        let files = try await connection.list(folder.path)
        guard let film = files.first(where: { $0.name == "Tập 2.mp4" }), film.size == 22_400_000 else { throw Wrong(text: files.map(\.name).joined(separator: ", ")) }
        let got = try await NasDownload.run(try await connection.source(film.path), folder: try self.folder("nas"), meter: DownloadMeter())
        let sum = SHA256.hash(data: try Data(contentsOf: got)).map { String(format: "%02x", $0) }.joined()
        let whole = SHA256.hash(data: (0..<700_000).reduce(into: Data()) { out, _ in out.append(contentsOf: SHA256.hash(data: Data("x".utf8))) }).map { String(format: "%02x", $0) }.joined()
        guard sum == whole else { throw Wrong(text: "nội dung tải về khác") }
        // Đứt giữa chừng rồi tải tiếp (FTP).
        if server.kind == .ftp {
            let part = try self.folder("nas2")
            try Data(contentsOf: got).prefix(9_000_001).write(to: part.appending(path: "file.part"))
            try "22400000".write(to: part.appending(path: "ftp-size"), atomically: true, encoding: .utf8)
            let again = try await NasDownload.run(try await connection.source(film.path), folder: part, meter: DownloadMeter())
            guard try Data(contentsOf: again) == Data(contentsOf: got) else { throw Wrong(text: "tải tiếp bị sai") }
        }
        let model = NasModel()
        let found = try await model.find("/srv/disk/data/Phim bộ/Tập 2.mp4", in: connection)
        return "\(film.size) byte khớp, tìm ra “\(found.path)”"
    }

    private func browser() async throws -> String {
        await WebTunnel.shared.apply()
        let before = WebTunnel.shared.served
        let config = WKWebViewConfiguration()
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 300, height: 300), configuration: config)
        guard let url = URL(string: "https://example.com/") else { return "" }
        web.load(URLRequest(url: url))
        while web.title?.isEmpty != false { try await Task.sleep(for: .milliseconds(200)) }
        guard WebTunnel.shared.served > before else { throw Wrong(text: "trang mở được nhưng không đi qua proxy") }
        return web.title ?? ""
    }

    private func bigFile() async throws -> String {
        let data = Data((0..<9_500_000).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ $0 >> 8) })
        let server = LocalServer { _ in LocalServer.Answer(type: "video/mp4", body: data) }
        let port = try await server.start()
        let folder = try folder("big")
        guard let url = URL(string: "http://127.0.0.1:\(port)/phim.mp4") else { return "" }
        let file = try await FileDownload.run(url, headers: [:], folder: folder, meter: DownloadMeter()).file
        guard SHA256.hash(data: try Data(contentsOf: file)) == SHA256.hash(data: data) else { throw Wrong(text: "nội dung khác") }
        return "\(data.count) byte khớp"
    }

    private func folder(_ name: String) throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "selftest-" + name)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private var host: LocalServer?

    /// Bốn mẩu phim mẫu của Apple, nếu cần thì dán ảnh giả phía trước; trả về địa chỉ danh sách chỉ có trong máy.
    private func playlist(disguised: Bool) async throws -> URL {
        var parts: [Data] = []
        for i in 0..<4 {
            let (data, status) = try await get(Self.samples + "fileSequence\(i).ts")
            guard status == 200 else { throw Wrong(text: "mẩu \(i): mã \(status)") }
            let fake = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) + Data((0..<90_000).map { _ in UInt8.random(in: 0...255) })
            parts.append(disguised ? fake + data : data)
        }
        let pieces = parts
        let server = LocalServer { path in
            guard let i = Int(path.dropFirst()), pieces.indices.contains(i) else { return LocalServer.Answer(status: 404) }
            return LocalServer.Answer(type: disguised ? "image/png" : "video/mp2t", body: pieces[i])
        }
        host = server
        let port = try await server.start()
        // Không ghi dấu kết thúc, như trang quên ghi.
        let text = "#EXTM3U\r\n#EXT-X-TARGETDURATION:10\r\n" + pieces.indices.map { "#EXTINF:10,\r\nhttp://127.0.0.1:\(port)/\($0)\r\n" }.joined()
        guard let raw = SavedPlaylist.save(text) else { throw Wrong(text: "không ghi được danh sách") }
        var list = try await HLSPlaylist.read(raw, headers: [:])
        guard list.isLive, await !HLSPlaylist.stillGrowing(list, raw, headers: [:], known: [:]) else { throw Wrong(text: "nhận nhầm là trực tiếp") }
        list.isLive = false
        guard let full = list.complete, let copy = SavedPlaylist.save(full) else { throw Wrong(text: "không chép được danh sách") }
        return copy
    }

    private func hls(disguised: Bool) async throws -> String {
        let url = try await playlist(disguised: disguised)
        let got = try await HLSDownload.run(url, audio: nil, headers: [:], folder: try folder("hls"), meter: DownloadMeter())
        guard got.ext == "mp4" else { throw Wrong(text: "ra ." + got.ext) }
        let film = AVURLAsset(url: got.file)
        let seconds = try await film.load(.duration).seconds
        let tracks = try await film.load(.tracks).map { $0.mediaType.rawValue }
        guard seconds > 35, tracks.contains("vide"), tracks.contains("soun"), try await film.load(.isPlayable) else {
            throw Wrong(text: "phim \(seconds) giây, rãnh \(tracks)")
        }
        return String(format: "%.1f giây, ", seconds) + tracks.joined(separator: "+")
    }

    /// Trang có khung khác máy chủ chứa phim, kèm một link mà máy chủ từ chối.
    private func pageFilm() async throws -> String {
        let url = try await playlist(disguised: false)
        let film = try Data(contentsOf: try await HLSDownload.run(url, audio: nil, headers: [:], folder: try folder("trang"), meter: DownloadMeter()).file)
        let server = LocalServer { path in
            switch path {
            case "/trang": return LocalServer.Answer(type: "text/html", body: Data(#"<title>Thử</title><script>fetch('/mat.mp4').catch(function(){})</script><iframe width=300 height=200 src="/khung"></iframe>"#.utf8))
            case "/khung": return LocalServer.Answer(type: "text/html", body: Data(#"<video src="/phim.mp4" muted autoplay playsinline width=280></video>"#.utf8))
            case "/phim.mp4": return LocalServer.Answer(type: "video/mp4", body: film)
            default: return LocalServer.Answer(status: 404)
            }
        }
        let port = try await server.start()
        let model = BrowserModel()
        let tab = BrowserTab(browser: model)
        guard let page = URL(string: "http://127.0.0.1:\(port)/trang") else { return "" }
        tab.open(page)
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }.first
        if let web = tab.web { window?.addSubview(web) }
        defer { tab.sleep() }
        while tab.film == nil || tab.film?.isPaused == true { try await Task.sleep(for: .milliseconds(200)) }
        guard let first = tab.film, first.length > 35 else { throw Wrong(text: "độ dài \(tab.film?.length ?? 0)") }
        guard await tab.send("skip", 10), await tab.send("skip", 10), await tab.send("rate", 1.5) else { throw Wrong(text: "không ra lệnh được") }
        try await Task.sleep(for: .seconds(2))
        await tab.refreshFilm()
        guard let then = tab.film, then.time > 20, then.rate == 1.5 else { throw Wrong(text: "tua ra \(tab.film?.time ?? -1), tốc độ \(tab.film?.rate ?? -1)") }
        await tab.send("full")
        try await Task.sleep(for: .seconds(3))
        await tab.refreshFilm()
        let full = tab.film?.isFull == true
        while tab.videos.first(where: { $0.url.lastPathComponent == "mat.mp4" })?.refused == nil { try await Task.sleep(for: .milliseconds(200)) }
        let good = tab.videos.first { $0.url.lastPathComponent == "phim.mp4" }
        guard good != nil, good?.refused == nil else { throw Wrong(text: "link tốt bị báo nhầm") }
        return "tua tới \(Int(then.time)) giây, 1,5x, toàn màn hình: \(full), cửa sổ nhỏ: \(then.canFloat), link 404 nhận đúng"
    }

    private func watch() async throws -> String {
        let url = try await playlist(disguised: true)
        let local = try await HLSProxy.shared.open(url, headers: [:])
        let player = VLCMediaPlayer(options: ["--network-caching=1000"])
        let screen = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        player.drawable = screen
        player.media = VLCMedia(url: local)
        player.play()
        defer {
            player.stop()
            Task { await HLSProxy.shared.close() }
        }
        while player.time.intValue < 3000 {
            if player.state == .error { throw Wrong(text: "VLC báo lỗi") }
            try await Task.sleep(for: .milliseconds(200))
        }
        player.time = VLCTime(int: 25_000)
        while player.time.intValue < 26_000 { try await Task.sleep(for: .milliseconds(200)) }
        return "phát được, tua tới \(player.time.intValue / 1000) giây được, hình \(Int(player.videoSize.width))x\(Int(player.videoSize.height))"
    }
}
#endif
