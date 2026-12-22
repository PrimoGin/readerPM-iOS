import Foundation
import VLCKitSPM

/// Một VLC chạy ngầm chỉ để đọc tiếng: không hình, không loa, nhanh hết mức máy và mạng cho phép.
/// Mở được mọi thứ trình phát chính mở được (mkv, AC-3, SMB, HLS...).
final class SoundReader: @unchecked Sendable {
    private let tap: OpaquePointer
    private var player: VLCMediaPlayer?
    /// Mili giây trong phim của mẫu tiếng đầu tiên.
    private let base: Int64
    // Chỉ luồng nghe đụng tới.
    private var shift: Int64 = 0
    private var lastAt: Int64 = 0
    private lazy var settled = base == 0
    private let lock = NSLock()
    private var stopped = false
    private var ended = false
    private var gotSound = false
    private var hasSound: Bool { lock.withLock { gotSound } }

    /// Gọi ở luồng chính.
    @MainActor
    init(_ link: PlayLink, start: SoundStart, track: Int32?) throws {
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
        let player = VLCMediaPlayer(options: ["--http-reconnect", "--network-caching=1500", "--no-sub-autodetect-file"])
        let media = VLCMedia(url: url)
        for option in options { media.addOption(option) }
        var text = [CChar](repeating: 0, count: 700)
        pcm_tap_option(tap, &text, text.count)
        media.addOption(String(cString: text))
        media.addOption(":no-sout-all") // chỉ một rãnh tiếng, không trộn hai tiếng
        if let track, track >= 0 { media.addOption(":audio-track-id=\(track)") }
        if start.seek > 0 {
            media.addOption(String(format: ":start-time=%.3f", start.seek))
            // Mở ở thế đứng yên cho VLC nhảy xong đã, không thì nó nhả vài mẩu tiếng đầu phim trước khi nhảy.
            media.addOption(":start-paused")
        }
        player.media = media
        self.player = player
        player.play()
        guard start.seek > 0 else { return }
        Task { @MainActor [weak self] in
            // Bảo chạy tới khi có tiếng: lệnh tới sớm quá, lúc VLC chưa mở xong link, thì bị bỏ qua.
            for _ in 0..<200 {
                try? await Task.sleep(for: .milliseconds(300))
                guard let self, let player = self.player, !self.hasSound, !self.isOver else { return }
                player.play()
            }
        }
    }

    /// Chờ tối đa 0,3 giây. Không có gì thì trả 0.
    func read(_ out: inout [Int16]) -> (count: Int, at: Int64) {
        var at: Int64 = 0
        let n = Int(pcm_tap_read(tap, &out, Int32(out.count), 300, &at))
        // Vẫn lọt tiếng đầu phim thì giờ nhảy vọt đúng bằng `base`: từ đó giờ của VLC chính là giờ trong phim.
        if n > 0 && !settled {
            lock.withLock { gotSound = true }
            if at - lastAt > 1000 && abs(at - base) < 3000 { shift = -base }
            settled = at > 8000
            lastAt = at
        }
        return (n, base + shift + at)
    }

    /// VLC đã đọc hết (hoặc hỏng) và không còn tiếng nào chờ.
    var isOver: Bool {
        lock.lock()
        defer { lock.unlock() }
        return stopped || ended
    }

    /// Luồng chính nhìn trạng thái VLC vài lần mỗi giây.
    @MainActor
    func check() {
        guard let player else { return }
        switch player.state {
        case .ended, .error, .stopped:
            // Lúc mới mở VLC cũng ở trạng thái "đã dừng".
            guard player.state != .stopped || started else { return }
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
/// VLC nhảy tới giữa phim MP4 và HLS thì lùi về hình khoá hoặc đầu mẩu phía trước, và không báo lùi bao nhiêu
/// (đã đo: tới 13 giây). Nên app tự tìm đúng chỗ đó; không tìm được thì đọc từ đầu phim.
struct SoundStart: Sendable {
    /// Giây đưa cho VLC.
    var seek: Double = 0
    /// Mili giây thật của mẫu tiếng đầu tiên.
    var base: Int64 = 0

    typealias Read = @Sendable (ClosedRange<Int64>) async throws -> Data

    private static func at(_ seconds: Double) -> SoundStart {
        seconds <= 0 ? SoundStart() : SoundStart(seek: seconds + 0.02, base: Int64(seconds * 1000))
    }

    static func find(_ link: PlayLink, wanted ms: Int64, isHLS: Bool, read: Read?) async -> SoundStart {
        guard ms > 2000 else { return SoundStart() }
        let want = Double(ms) / 1000
        if isHLS { return (try? await playlist(link, want)) ?? SoundStart() }
        guard let read = read ?? link.reader, let head = try? await read(0...15), head.count == 16 else { return SoundStart() }
        let b = [UInt8](head)
        if b[4..<8].elementsEqual(Array("ftyp".utf8)) {
            return at((try? await MP4Keys.last(before: want, read)) ?? 0)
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

/// Đọc bảng hình khoá của file MP4.
enum MP4Keys {
    private struct Box {
        let type: String
        let body: Range<Int>
    }

    /// Giây của hình khoá gần nhất không muộn hơn `want`; `nil` khi file kiểu cắt mảnh hoặc không đọc được.
    static func last(before want: Double, _ read: SoundStart.Read) async throws -> Double? {
        guard let moov = try await movie(read) else { return nil }
        return find(moov, want)
    }

    /// Tìm khối `moov`, có thể nằm đầu hoặc cuối file.
    private static func movie(_ read: SoundStart.Read) async throws -> [UInt8]? {
        var at: Int64 = 0
        for _ in 0..<64 {
            let head = [UInt8](try await read(at...(at + 15)))
            guard head.count == 16 else { return nil }
            var size = Int64(number(head, 0, 4)), skip: Int64 = 8
            let type = String(decoding: head[4..<8], as: UTF8.self)
            if size == 1 {
                size = Int64(clamping: number(head, 8, 8))
                skip = 16
            }
            guard size > skip, type != "moof" else { return nil }
            if type == "moov" {
                guard size < 40_000_000 else { return nil }
                return [UInt8](try await read((at + skip)...(at + size - 1)))
            }
            at += size
        }
        return nil
    }

    static func find(_ moov: [UInt8], _ want: Double) -> Double? {
        let top = boxes(moov, 0..<moov.count)
        guard !top.contains(where: { $0.type == "mvex" }) else { return nil }
        for trak in top where trak.type == "trak" {
            let parts = boxes(moov, trak.body)
            guard let mdia = parts.first(where: { $0.type == "mdia" }) else { continue }
            let media = boxes(moov, mdia.body)
            guard let hdlr = media.first(where: { $0.type == "hdlr" }), hdlr.body.count >= 12,
                  String(decoding: moov[(hdlr.body.lowerBound + 8)..<(hdlr.body.lowerBound + 12)], as: UTF8.self) == "vide",
                  let mdhd = media.first(where: { $0.type == "mdhd" }), let minf = media.first(where: { $0.type == "minf" }),
                  let stbl = boxes(moov, minf.body).first(where: { $0.type == "stbl" }) else { continue }
            let scale = Double(number(moov, mdhd.body.lowerBound + (moov[mdhd.body.lowerBound] == 1 ? 20 : 12), 4))
            let tables = boxes(moov, stbl.body)
            guard scale > 0, let stts = tables.first(where: { $0.type == "stts" }) else { return nil }
            // Không có bảng hình khoá nghĩa là hình nào cũng nhảy tới được.
            guard let stss = tables.first(where: { $0.type == "stss" }) else { return want }

            // Phần đầu bị cắt theo danh sách chỉnh sửa (thường là độ trễ của khung B).
            var cut = 0.0
            if let edts = parts.first(where: { $0.type == "edts" }), let elst = boxes(moov, edts.body).first(where: { $0.type == "elst" }) {
                let long = moov[elst.body.lowerBound] == 1, size = long ? 20 : 12
                for i in 0..<Int(number(moov, elst.body.lowerBound + 4, 4)) where elst.body.lowerBound + 8 + (i + 1) * size <= elst.body.upperBound {
                    let spot = elst.body.lowerBound + 8 + i * size + (long ? 8 : 4)
                    let media = long ? Int64(bitPattern: number(moov, spot, 8)) : Int64(Int32(bitPattern: UInt32(number(moov, spot, 4))))
                    if media >= 0 {
                        cut = Double(media) / scale
                        break
                    }
                }
            }

            // Giờ của từng hình khoá, tính dần theo bảng độ dài khung.
            let runs = Int(number(moov, stts.body.lowerBound + 4, 4)), keys = Int(number(moov, stss.body.lowerBound + 4, 4))
            guard stts.body.lowerBound + 8 + runs * 8 <= stts.body.upperBound, stss.body.lowerBound + 8 + keys * 4 <= stss.body.upperBound else { return nil }
            var run = 0, first: Int64 = 1, start: Int64 = 0, best = 0.0
            for k in 0..<keys {
                let sample = Int64(number(moov, stss.body.lowerBound + 8 + k * 4, 4))
                while run < runs {
                    let count = Int64(number(moov, stts.body.lowerBound + 8 + run * 8, 4))
                    guard sample >= first + count else { break }
                    start += count * Int64(number(moov, stts.body.lowerBound + 12 + run * 8, 4))
                    first += count
                    run += 1
                }
                guard run < runs else { break }
                let time = Double(start + (sample - first) * Int64(number(moov, stts.body.lowerBound + 12 + run * 8, 4))) / scale - cut
                if time > want { break }
                best = max(0, time)
            }
            return best
        }
        return want // chỉ có tiếng: nhảy đâu cũng đúng
    }

    private static func boxes(_ d: [UInt8], _ span: Range<Int>) -> [Box] {
        var out: [Box] = []
        var at = span.lowerBound
        while at + 8 <= span.upperBound {
            var size = Int(clamping: number(d, at, 4)), skip = 8
            if size == 1, at + 16 <= span.upperBound {
                size = Int(clamping: number(d, at + 8, 8))
                skip = 16
            } else if size == 0 {
                size = span.upperBound - at
            }
            guard size >= skip, size <= span.upperBound - at else { break }
            out.append(Box(type: String(decoding: d[(at + 4)..<(at + 8)], as: UTF8.self), body: (at + skip)..<(at + size)))
            at += size
        }
        return out
    }

    /// Số nguyên đầu lớn; đọc quá cuối thì coi là 0.
    private static func number(_ d: [UInt8], _ at: Int, _ bytes: Int) -> UInt64 {
        guard at >= 0, at + bytes <= d.count else { return 0 }
        return d[at..<(at + bytes)].reduce(0) { $0 << 8 | UInt64($1) }
    }
}
