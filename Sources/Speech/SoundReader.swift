import Foundation
import VLCKitSPM

/// Một VLC chạy ngầm chỉ để đọc tiếng: không hình, không loa, nhanh hết mức máy và mạng cho phép.
/// Mở được mọi thứ trình phát chính mở được (mkv, AC-3, SMB, HLS...).
final class SoundReader: @unchecked Sendable {
    private let tap: OpaquePointer
    private var player: VLCMediaPlayer?
    /// Mili giây trong phim của mẫu tiếng đầu tiên.
    private let base: Int64
    let address: URL
    /// Mã bản phim đang lấy tiếng (`g=` trong link PikPak). Phim MP4 đọc qua máy chủ trong máy nên phải nhớ từ link gốc.
    let copy: String
    // Chỉ luồng nghe đụng tới.
    private var shift: Int64 = 0
    private var lastAt: Int64 = 0
    private lazy var settled = base == 0
    private let lock = NSLock()
    private var stopped = false
    private var ended = false
    /// Mốc giờ của mẫu tiếng cuối cùng đã đọc và lúc đọc được nó.
    private var lastMs: Int64 = -1
    private var lastRead = Date()

    /// Gọi ở luồng chính.
    @MainActor
    init(_ link: PlayLink, start: SoundStart, track: Int32?, origin: URL? = nil) throws {
        guard let tap = pcm_tap_new(20) else { throw NasError("Hết bộ nhớ để đọc tiếng phim.") }
        self.tap = tap
        base = start.base
        var url = link.url
        var options = link.options
        // Phim có tiếng ở link riêng thì chỉ cần đọc link đó.
        if let i = options.firstIndex(where: { $0.hasPrefix(":input-slave=") }), let side = URL(string: String(options[i].dropFirst(13))) {
            url = side
            options.remove(at: i)
        }
        address = url
        copy = URLComponents(url: origin ?? url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "g" }?.value ?? ""
        // Tiếng MP4 lấy từ máy chủ trong chính iPhone, không cần VLC gom sẵn lâu.
        let isCut = start.link != nil
        let player = VLCMediaPlayer(options: ["--http-reconnect", "--network-caching=\(isCut ? 300 : 1500)", "--no-sub-autodetect-file"])
        let media = VLCMedia(url: url)
        for option in options { media.addOption(option) }
        var text = [CChar](repeating: 0, count: 700)
        pcm_tap_option(tap, &text, text.count)
        media.addOption(String(cString: text))
        media.addOption(":no-sout-all") // chỉ một rãnh tiếng, không trộn hai tiếng
        if let track, track >= 0 { media.addOption(":audio-track-id=\(track)") }
        if start.seek > 0 { media.addOption(String(format: ":start-time=%.3f", start.seek)) }
        player.media = media
        self.player = player
        player.play()
    }

    /// Chờ tối đa 0,3 giây. Không có gì thì trả 0.
    func read(_ out: inout [Int16]) -> (count: Int, at: Int64) {
        var at: Int64 = 0
        let n = Int(pcm_tap_read(tap, &out, Int32(out.count), 300, &at))
        if n > 0 { PikPakTrace.shared.mark(.first) }
        // VLC đôi khi nhả vài mẩu tiếng đầu phim rồi mới nhảy. Khi đó giờ của nó vọt lên đúng bằng `base`, và từ đó
        // giờ của VLC chính là giờ trong phim.
        if n > 0 && !settled {
            if at - lastAt > 1000 && abs(at - base) < 3000 { shift = -base }
            settled = at > 8000
            lastAt = at
        }
        if n > 0 {
            lock.lock()
            lastMs = base + shift + at + Int64(n) / 16
            lastRead = Date()
            lock.unlock()
        }
        return (n, base + shift + at)
    }

    /// VLC đã đọc hết (hoặc hỏng) và không còn tiếng nào chờ.
    var isOver: Bool {
        lock.lock()
        defer { lock.unlock() }
        return stopped || ended
    }

    /// Luồng chính nhìn trạng thái VLC vài lần mỗi giây. `duration`: phim dài bao nhiêu mili giây, 0 là chưa biết.
    @MainActor
    func check(duration: Int64 = 0) {
        guard let player else { return }
        // Phòng khi VLC không báo hết: đã tới sát cuối phim và im vài giây thì là hết, để bộ nghe chốt nốt câu cuối.
        lock.lock()
        let hasSound = lastMs >= 0
        if duration > 0 && lastMs >= duration - 4000 && Date().timeIntervalSince(lastRead) > 3 { ended = true }
        lock.unlock()
        switch player.state {
        case .ended, .error, .stopped:
            // Lúc mới mở VLC cũng ở trạng thái "đã dừng".
            // Đoạn ngắn đọc xong chưa tới nửa giây, nên có tiếng rồi cũng tính là đã chạy.
            guard player.state != .stopped || started || hasSound else { return }
            lock.lock()
            ended = true
            lock.unlock()
        default:
            started = true
        }
    }

    @MainActor private var started = false

    /// Cho bài thử: VLC đang làm gì.
    @MainActor var stateText: String { player.map { VLCMediaPlayerStateToString($0.state) } ?? "đã dừng" }

    /// Gọi từ luồng nào cũng được, bao nhiêu lần cũng được.
    func stop() {
        lock.lock()
        let first = !stopped
        stopped = true
        lock.unlock()
        guard first else { return }
        pcm_tap_close(tap)
        // Dừng VLC có thể phải chờ mạng: làm ngoài luồng chính và giữ bộ hứng tới khi nó dừng hẳn.
        DispatchQueue.main.async { [self] in
            let old = player
            player = nil
            DispatchQueue.global().async { [self] in
                old?.stop()
                DispatchQueue.global().asyncAfter(deadline: .now() + 5) { [self] in
                    _ = old
                    pcm_tap_free(tap)
                }
            }
        }
    }
}

/// Bắt đầu đọc tiếng ở đâu để biết chính xác mốc giờ.
/// VLC nhảy tới giữa phim thì lùi về hình khoá hoặc đầu mẩu phía trước mà không báo lùi bao nhiêu (đã đo: tới
/// 13 giây), còn với MP4 qua mạng thì phần lớn các lần mất luôn tiếng. Nên: MP4 thì app tự cắt lấy phần tiếng, HLS thì
/// tính theo danh sách mẩu; loại không tính được thì đọc từ đầu phim.
struct SoundStart: Sendable {
    /// Giây đưa cho VLC.
    var seek: Double = 0
    /// Mili giây thật của mẫu tiếng đầu tiên.
    var base: Int64 = 0
    /// Có giá trị thì đọc link này thay cho link phim.
    var link: PlayLink?
    /// Bảng mục lục của MP4, giữ lại để lượt sau khỏi tải lại.
    var index: [UInt8]?

    typealias Read = @Sendable (ClosedRange<Int64>) async throws -> Data

    private static func at(_ seconds: Double) -> SoundStart {
        seconds <= 0 ? SoundStart() : SoundStart(seek: seconds + 0.02, base: Int64(seconds * 1000))
    }

    static func find(_ link: PlayLink, wanted ms: Int64, isHLS: Bool, track: Int32? = nil, read: Read?, index: [UInt8]? = nil, isWide: Bool? = nil) async -> SoundStart {
        guard ms > 2000 else { return SoundStart(index: index) }
        let want = Double(ms) / 1000
        if isHLS { return (try? await playlist(link, want)) ?? SoundStart() }
        guard let read = read ?? link.reader, let head = try? await read(0...15), head.count == 16 else { return SoundStart() }
        let b = [UInt8](head)
        if b[4..<8].elementsEqual(Array("ftyp".utf8)) {
            var moov = index
            if moov == nil {
                let began = Date()
                moov = try? await MP4Index.read(read, isWide: isWide ?? (link.url.scheme?.hasPrefix("http") == true && link.url.host != "127.0.0.1"))
                if let moov { PikPakTrace.shared.note("mục lục phim: \(moov.count / 1024) KB trong \(Int(Date().timeIntervalSince(began) * 1000)) mili giây") }
            }
            guard let moov else { return SoundStart() }
            guard let cut = try? await SoundCuts.shared.add(moov, track: track, from: want, read) else { return SoundStart(index: moov) }
            return SoundStart(base: Int64(cut.start * 1000), link: cut.link, index: moov)
        }
        // MKV và WebM: VLC tự bỏ phần thừa nên đúng chỗ. TS chỉ đúng khi là file trên máy.
        if b.starts(with: [0x1A, 0x45, 0xDF, 0xA3]) || (b[0] == 0x47 && link.url.isFileURL) { return at(want) }
        return SoundStart()
    }

    private static func playlist(_ link: PlayLink, _ want: Double) async throws -> SoundStart {
        var url = link.url
        for _ in 0..<2 {
            var request = URLRequest(url: url, timeoutInterval: 30)
            for (name, value) in link.httpHeaders { request.setValue(value, forHTTPHeaderField: name) }
            let text = String(decoding: try await URLSession.shared.data(for: request).0, as: UTF8.self)
            let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            if text.contains("#EXT-X-STREAM-INF") {
                guard let first = lines.first(where: { !$0.hasPrefix("#") && !$0.isEmpty }), let next = URL(string: first, relativeTo: url) else { break }
                url = next.absoluteURL
                continue
            }
            var sum = 0.0
            for line in lines where line.hasPrefix("#EXTINF:") {
                let length = Double(line.dropFirst(8).prefix { $0 != "," }) ?? 0
                if sum + length > want { break }
                sum += length
            }
            return at(sum)
        }
        return SoundStart()
    }
}

extension PlayLink {
    /// Tuỳ chọn của VLC đổi thành header HTTP.
    var httpHeaders: [String: String] {
        var headers: [String: String] = [:]
        for option in options {
            if option.hasPrefix(":http-user-agent=") { headers["User-Agent"] = String(option.dropFirst(17)) }
            if option.hasPrefix(":http-referrer=") { headers["Referer"] = String(option.dropFirst(15)) }
        }
        if let user = url.user(percentEncoded: false) {
            headers["Authorization"] = "Basic " + Data((user + ":" + (url.password(percentEncoded: false) ?? "")).utf8).base64EncodedString()
        }
        return headers
    }

    /// Địa chỉ bỏ tên đăng nhập (WebDAV để trong địa chỉ vì VLC chỉ nhận kiểu đó).
    var plainURL: URL {
        guard url.user != nil, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        parts.user = nil
        parts.password = nil
        return parts.url ?? url
    }

    /// Đọc từng khúc của file; `nil` với SMB và FTP.
    var reader: SoundStart.Read? {
        switch url.scheme?.lowercased() {
        case "file":
            let file = url
            return { span in
                let handle = try FileHandle(forReadingFrom: file)
                defer { try? handle.close() }
                try handle.seek(toOffset: UInt64(span.lowerBound))
                return try handle.read(upToCount: Int(span.upperBound - span.lowerBound + 1)) ?? Data()
            }
        case "http", "https":
            let address = plainURL, headers = httpHeaders
            return { try await DownloadNet.piece(address, headers, range: $0) }
        default:
            return nil
        }
    }
}

/// Tìm khối mục lục `moov` của file MP4, có thể nằm đầu hoặc cuối file.
enum MP4Index {
    /// `isWide`: xin bốn khúc cùng lúc. Mục lục phim dài nặng vài MB mà PikPak phát mỗi đường chậm, xin một đường thì ngồi chờ.
    static func read(_ read: @escaping SoundStart.Read, isWide: Bool = false) async throws -> [UInt8]? {
        var at: Int64 = 0
        for _ in 0..<64 {
            let head = [UInt8](try await read(at...(at + 15)))
            guard head.count == 16 else { return nil }
            func number(_ from: Int, _ count: Int) -> UInt64 { head[from..<(from + count)].reduce(0) { $0 << 8 | UInt64($1) } }
            var size = Int64(number(0, 4)), skip: Int64 = 8
            let type = String(decoding: head[4..<8], as: UTF8.self)
            if size == 1 {
                size = Int64(clamping: number(8, 8))
                skip = 16
            }
            guard size > skip, type != "moof" else { return nil }
            if type == "moov" {
                guard size < 40_000_000 else { return nil }
                return try await gather(read, at + skip, at + size - 1, isWide)
            }
            at += size
        }
        return nil
    }

    private static func gather(_ read: @escaping SoundStart.Read, _ from: Int64, _ to: Int64, _ isWide: Bool) async throws -> [UInt8] {
        let total = to - from + 1
        guard isWide, total > 512 * 1024 else { return [UInt8](try await read(from...to)) }
        let step = (total + 3) / 4
        return try await withThrowingTaskGroup(of: (Int, Data).self) { group in
            for i in 0..<4 {
                let start = from + Int64(i) * step
                guard start <= to else { break }
                group.addTask { (i, try await read(start...min(to, start + step - 1))) }
            }
            var parts: [Int: Data] = [:]
            for try await (i, data) in group { parts[i] = data }
            return parts.sorted { $0.key < $1.key }.reduce(into: []) { $0 += $1.value }
        }
    }
}

/// Đưa cho VLC riêng phần tiếng của phim MP4, bắt đầu đúng giây cần nghe (phần cắt nằm ở `mp4_sound.c`).
/// Vừa khỏi bắt VLC nhảy, vừa đỡ tải phần hình khi file có hình nặng.
actor SoundCuts {
    static let shared = SoundCuts()

    /// Bảng của C chỉ đọc sau khi tạo nên dùng từ luồng nào cũng được.
    private final class Cut: @unchecked Sendable {
        let raw: OpaquePointer
        let source: SoundStart.Read
        init(_ raw: OpaquePointer, _ source: @escaping SoundStart.Read) {
            self.raw = raw
            self.source = source
        }
        deinit { mp4_sound_free(raw) }

        /// Tiếng nằm rải trong phần hình: 256 KB tiếng (chừng 16 giây) có khi phải tải 4 MB phim. Khúc đầu xin chừng một giây cho
        /// tiếng ra ngay, các khúc sau lớn dần gấp đôi.
        static func size(at: Int64, most: Int) -> Int { min(most, Int(clamping: max(16_384, at))) }

        func piece(_ at: Int64, _ most: Int) async throws -> Data {
            let most = Self.size(at: at, most: most)
            var from: Int64 = 0, to: Int64 = 0
            guard mp4_sound_need(raw, at, Int64(most), &from, &to) == 1 else { return Data() }
            let began = Date()
            let got = [UInt8](try await source(from...to))
            if at == 0 { PikPakTrace.shared.source("MP4, khúc đầu \((to - from) / 1024) KB trong \(Int(Date().timeIntervalSince(began) * 1000)) mili giây") }
            var out = [UInt8](repeating: 0, count: most)
            let count = mp4_sound_cut(raw, at, Int64(most), got, from, Int64(got.count), &out)
            guard count > 0 else { throw NasError("Đọc thiếu phần tiếng của phim.") }
            return Data(out.prefix(Int(count)))
        }
    }

    private let token = UUID().uuidString
    private var cuts: [(id: Int, cut: Cut)] = []
    private var next = 0
    private lazy var server = LocalServer { try await SoundCuts.shared.answer($0) }

    func add(_ moov: [UInt8], track: Int32?, from seconds: Double, _ read: @escaping SoundStart.Read) async throws -> (link: PlayLink, start: Double)? {
        guard let raw = mp4_sound_new(moov, moov.count, track ?? -1, seconds) else { return nil }
        let cut = Cut(raw, read)
        let port = try await server.start()
        next += 1
        cuts.append((next, cut))
        if cuts.count > 3 { cuts.removeFirst() } // lượt đọc cũ đã dừng từ lâu
        let type = String(cString: mp4_sound_type(raw))
        guard let url = URL(string: "http://127.0.0.1:\(port)/\(token)/\(next)/tieng.\(type)") else { return nil }
        return (PlayLink(url: url), mp4_sound_start(raw))
    }

    private func answer(_ path: String) async throws -> LocalServer.Answer {
        let parts = path.split(separator: "/")
        guard parts.count == 3, parts[0] == token, let id = Int(parts[1]), let cut = cuts.first(where: { $0.id == id })?.cut else {
            return LocalServer.Answer(status: 404)
        }
        var reply = LocalServer.Answer(type: "audio/" + (parts[2].hasSuffix("mp3") ? "mpeg" : parts[2].hasSuffix("ac3") ? "ac3" : "aac"))
        reply.stream = LocalServer.Stream(size: mp4_sound_size(cut.raw), read: { try await cut.piece($0, $1) })
        return reply
    }
}
