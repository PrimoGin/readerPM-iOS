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
