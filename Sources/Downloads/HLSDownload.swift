import AVFoundation
import CommonCrypto
import Foundation

/// Danh sách các mẩu của một luồng HLS. Chuyển từ `HlsGrab.mediaOf`.
struct HLSSegments: Sendable {
    struct Key: Hashable, Sendable {
        let url: URL
        let iv: [UInt8]?
    }

    /// Phần đầu của fMP4, dùng chung cho nhiều mẩu.
    struct Start: Hashable, Sendable {
        let url: URL
        let range: ClosedRange<Int64>?
    }

    struct Piece: Sendable {
        let url: URL
        let key: Key?
        let sequence: Int64
        let range: ClosedRange<Int64>?
        let start: Start?
    }

    var pieces: [Piece] = []
    var isLive = false
    var isProtected = false
    var isMP4: Bool { pieces.contains { $0.start != nil } }

    init(_ text: String, base: URL) {
        isLive = !text.contains("#EXT-X-ENDLIST") && !text.contains("#EXT-X-PLAYLIST-TYPE:VOD")
        var sequence: Int64 = 0
        var key: Key?
        var start: Start?
        var pending: ClosedRange<Int64>?
        var nextOffset: Int64 = 0
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#EXT-X-MEDIA-SEQUENCE:") {
                sequence = Int64(line.dropFirst(22).trimmingCharacters(in: .whitespaces)) ?? 0
            } else if line.hasPrefix("#EXT-X-KEY:") {
                let a = Self.attributes(line)
                let format = a["KEYFORMAT"] ?? "identity"
                if a["METHOD"] == "NONE" {
                    key = nil
                } else if a["METHOD"] == "AES-128", format == "identity",
                          let url = a["URI"].flatMap({ URL(string: $0, relativeTo: base)?.absoluteURL }) {
                    key = Key(url: url, iv: a["IV"].flatMap(Self.hex))
                } else {
                    isProtected = true
                }
            } else if line.hasPrefix("#EXT-X-MAP:") {
                let a = Self.attributes(line)
                if let url = a["URI"].flatMap({ URL(string: $0, relativeTo: base)?.absoluteURL }) {
                    start = Start(url: url, range: a["BYTERANGE"].flatMap { Self.range($0, next: 0) })
                }
            } else if line.hasPrefix("#EXT-X-BYTERANGE:") {
                pending = Self.range(String(line.dropFirst(17)), next: nextOffset)
                if let pending { nextOffset = pending.upperBound + 1 }
            } else if !line.isEmpty, !line.hasPrefix("#"), let url = URL(string: line, relativeTo: base)?.absoluteURL {
                pieces.append(Piece(url: url, key: key, sequence: sequence, range: pending, start: start))
                sequence += 1
                pending = nil
            }
        }
    }

    static func attributes(_ line: String) -> [String: String] {
        var out: [String: String] = [:]
        for m in line.matches(of: #/([A-Z0-9-]+)=("[^"]*"|[^,]*)/#) {
            out[String(m.1)] = m.2.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        }
        return out
    }

    private static func range(_ text: String, next: Int64) -> ClosedRange<Int64>? {
        let parts = text.split(separator: "@").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let length = parts.first.flatMap({ Int64($0) }), length > 0 else { return nil }
        let start = parts.count > 1 ? Int64(parts[1]) ?? next : next
        return start...(start + length - 1)
    }

    private static func hex(_ text: String) -> [UInt8]? {
        var digits = text.lowercased().hasPrefix("0x") ? String(text.dropFirst(2)) : text
        guard digits.count <= 32 else { return nil }
        digits = String(repeating: "0", count: 32 - digits.count) + digits
        var out: [UInt8] = []
        var i = digits.startIndex
        while i < digits.endIndex {
            let j = digits.index(i, offsetBy: 2)
            guard let byte = UInt8(digits[i..<j], radix: 16) else { return nil }
            out.append(byte)
            i = j
        }
        return out
    }
}

/// Tải luồng HLS: từng mẩu một file riêng (dừng thì giữ lại), rồi nối thành một file và đổi vỏ sang .mp4 (không được thì để .ts).
enum HLSDownload {
    private static let workers = 6

    struct Result: Sendable {
        let file: URL
        let ext: String
        /// Tiếng riêng không ghép được vào hình: cất cạnh file phim, trình phát tự mở kèm.
        let audio: URL?
    }

    actor Keys {
        private var known: [URL: [UInt8]] = [:]

        func bytes(_ url: URL, _ headers: [String: String]) async throws -> [UInt8] {
            if let k = known[url] { return k }
            let data = try await DownloadNet.piece(url, headers)
            guard data.count == 16 else { throw DownloadRefused("Khoá giải mã của video không đúng.") }
            known[url] = Array(data)
            return Array(data)
        }
    }

    private actor Queue {
        private var next = 0
        private let count: Int
        init(count: Int) { self.count = count }

        func take() -> Int? {
            guard next < count else { return nil }
            next += 1
            return next - 1
        }
    }

    static func run(_ url: URL, audio: URL?, headers: [String: String], folder: URL,
                    meter: DownloadMeter) async throws -> Result {
        let picture = try await load(url, headers)
        let sound: HLSSegments?
        if let audio { sound = try await load(audio, headers) } else { sound = nil }
        meter.change { $0.totalPieces = picture.pieces.count + (sound?.pieces.count ?? 0) }

        let video = try await grab(picture, headers, folder.appending(path: "video"), meter)
        let joined = folder.appending(path: "joined.mp4")
        guard let sound else {
            if !picture.isMP4, try await Remux.toMP4(video, audio: nil, into: joined, meter: meter) {
                return Result(file: joined, ext: "mp4", audio: nil)
            }
            return Result(file: video, ext: picture.isMP4 ? "mp4" : "ts", audio: nil)
        }
        let track = try await grab(sound, headers, folder.appending(path: "audio"), meter)

        meter.change { $0.note = "Đang ghép hình với tiếng" }
        if picture.isMP4 && sound.isMP4 {
            if await combine(video, track, into: joined) { return Result(file: joined, ext: "mp4", audio: nil) }
        } else if !picture.isMP4 && !sound.isMP4, try await Remux.toMP4(video, audio: track, into: joined, meter: meter) {
            return Result(file: joined, ext: "mp4", audio: nil)
        }
        return Result(file: video, ext: picture.isMP4 ? "mp4" : "ts", audio: track)
    }

    /// Tải một danh sách; kèm địa chỉ cuối cùng để tính link bên trong.
    static func text(_ url: URL, _ headers: [String: String]) async throws -> (String, URL) {
        if url.isFileURL { return (try SavedPlaylist.read(url), url) }
        let (data, response) = try await DownloadNet.session(for: url, headers).data(for: DownloadNet.request(url, headers))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw DownloadNet.refusal(status) }
        return (String(decoding: data, as: UTF8.self), response.url ?? url)
    }

    private static func load(_ url: URL, _ headers: [String: String]) async throws -> HLSSegments {
        let (text, base) = try await Self.text(url, headers)
        // Vẫn là danh sách nhiều chất lượng: lấy bản cao nhất.
        if let best = HLSPlaylist.variants(in: text, base: base).first, best.url != url {
            return try await load(best.url, headers)
        }
        let list = HLSSegments(text, base: base)
        if list.isProtected { throw DownloadRefused("Video có khoá bản quyền, app không tải.") }
        if list.pieces.isEmpty { throw DownloadRefused("Danh sách video trống.") }
        if list.isLive {
            // Có trang quên ghi dấu kết thúc: hỏi lại, danh sách đứng yên thì là phim trọn.
            let longest = text.split(whereSeparator: \.isNewline).filter { $0.hasPrefix("#EXTINF:") }
                .compactMap { Double($0.dropFirst(8).prefix { $0 != "," }) }.max() ?? 6
            try await Task.sleep(for: .seconds(min(max(longest, 4) + 2, 12)))
            let (again, _) = try await Self.text(url, headers)
            let later = HLSSegments(again, base: base)
            if later.pieces.count != list.pieces.count || later.pieces.last?.sequence != list.pieces.last?.sequence {
                throw DownloadRefused("Đây là luồng trực tiếp, app chưa tải được.")
            }
        }
        return list
    }

    /// Việc nối đang tới đâu. Nối xong mẩu nào xoá mẩu đó cho đỡ tốn chỗ, nên phải ghi lại để tắt ngang vẫn nối tiếp được.
    private struct Joined: Codable {
        var count = 0
        var length: UInt64 = 0
        var total: Int
    }

    private static func grab(_ list: HLSSegments, _ headers: [String: String], _ home: URL,
                             _ meter: DownloadMeter) async throws -> URL {
        let files = FileManager.default
        let stateFile = home.appending(path: "joined.json")
        let out = home.appending(path: "all.bin")
        var joined = (try? Data(contentsOf: stateFile)).flatMap { try? JSONDecoder().decode(Joined.self, from: $0) }
        if joined?.total != list.pieces.count {
            // Lần đầu, hoặc trang đã đổi danh sách: bỏ mẩu cũ, trộn vào sẽ hỏng phim.
            try? files.removeItem(at: home)
            joined = Joined(total: list.pieces.count)
            try files.createDirectory(at: home, withIntermediateDirectories: true)
            try JSONEncoder().encode(joined).write(to: stateFile, options: .atomic)
        }
        var progress = joined ?? Joined(total: list.pieces.count)
        func place(_ i: Int) -> URL { home.appending(path: String(format: "p%06d", i)) }

        var have = progress.count
        var bytes = Int64(progress.length)
        for i in progress.count..<list.pieces.count {
            if let size = try? files.attributesOfItem(atPath: place(i).path)[.size] as? NSNumber {
                have += 1
                bytes += size.int64Value
            }
        }
        meter.change { $0.pieces += have; $0.bytes += bytes }

        let queue = Queue(count: list.pieces.count)
        let keys = Keys()
        let skip = progress.count
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<workers {
                group.addTask {
                    while let i = await queue.take() {
                        let target = home.appending(path: String(format: "p%06d", i))
                        if i < skip || FileManager.default.fileExists(atPath: target.path) { continue }
                        let data = try await piece(list.pieces[i], headers, keys)
                        try data.write(to: target, options: .atomic)
                        meter.change { $0.pieces += 1; $0.bytes += Int64(data.count) }
                    }
                }
            }
            try await group.waitForAll()
        }

        meter.change { $0.note = "Đang nối các mẩu" }
        if !files.fileExists(atPath: out.path) { files.createFile(atPath: out.path, contents: nil) }
        let handle = try FileHandle(forWritingTo: out)
        defer { try? handle.close() }
        try handle.truncate(atOffset: progress.length)
        try handle.seekToEnd()
        var start: HLSSegments.Start? = progress.count > 0 ? list.pieces[progress.count - 1].start : nil
        for i in progress.count..<list.pieces.count {
            try Task.checkCancellation()
            if let needed = list.pieces[i].start, needed != start {
                try handle.write(contentsOf: try await DownloadNet.piece(needed.url, headers, range: needed.range))
                start = needed
            }
            try handle.write(contentsOf: try Data(contentsOf: place(i)))
            progress.count = i + 1
            progress.length = try handle.offset()
            // Ghi dấu 20 mẩu một lần; mẩu chỉ xoá sau khi dấu đã nằm trên đĩa.
            if progress.count % 20 == 0 || progress.count == list.pieces.count {
                try handle.synchronize()
                try JSONEncoder().encode(progress).write(to: stateFile, options: .atomic)
                for old in max(0, progress.count - 20)..<progress.count { try? files.removeItem(at: place(old)) }
            }
        }
        meter.change { $0.note = nil }
        return out
    }

    static func piece(_ p: HLSSegments.Piece, _ headers: [String: String], _ keys: Keys) async throws -> Data {
        var data = try await DownloadNet.piece(p.url, headers, range: p.range)
        if let key = p.key {
            let secret = try await keys.bytes(key.url, headers)
            data = try decrypt(data, key: secret, iv: key.iv ?? vector(p.sequence))
        }
        return p.start == nil ? clean(data) : data
    }

    /// Không ghi IV thì IV là số thứ tự của mẩu, 16 byte, byte lớn trước.
    private static func vector(_ sequence: Int64) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: 16)
        for i in 0..<8 { out[15 - i] = UInt8(truncatingIfNeeded: sequence >> Int64(8 * i)) }
        return out
    }

    static func decrypt(_ data: Data, key: [UInt8], iv: [UInt8]) throws -> Data {
        var out = Data(count: data.count + kCCBlockSizeAES128)
        let room = out.count
        var written = 0
        let status = out.withUnsafeMutableBytes { target in
            data.withUnsafeBytes { source in
                CCCrypt(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                        key, key.count, iv, source.baseAddress, data.count, target.baseAddress, room, &written)
            }
        }
        guard status == kCCSuccess else { throw DownloadRefused("Không giải mã được video.") }
        return out.prefix(written)
    }

    /// Có trang đặt đầu file ảnh trước mỗi mẩu MPEG-TS; bỏ phần đó, bắt đầu từ byte đồng bộ 0x47 thật.
    /// Đầu là ảnh thật (PNG, JPEG, GIF, WebP) thì ảnh có thể to, tìm xa hơn.
    static func clean(_ data: Data) -> Data {
        let start = [UInt8](data.prefix(4))
        let isPicture = [[0x89, 0x50, 0x4E, 0x47], [0xFF, 0xD8, 0xFF], [0x47, 0x49, 0x46, 0x38], [0x52, 0x49, 0x46, 0x46]]
            .contains { (mark: [UInt8]) in start.starts(with: mark) }
        let reach = min(data.count - 376, isPicture ? 4 * 1024 * 1024 : 64 * 1024)
        guard reach > 0 else { return data }
        let found = data.withUnsafeBytes { (d: UnsafeRawBufferPointer) -> Int? in
            (0..<reach).first { i in
                d[i] == 0x47 && d[i + 188] == 0x47 && d[i + 376] == 0x47 && (i + 564 >= d.count || d[i + 564] == 0x47)
            }
        }
        guard let found, found > 0 else { return data }
        return Data(data.dropFirst(found))
    }

    /// Ghép hình và tiếng fMP4 bằng bộ của Apple, không nén lại.
    static func combine(_ video: URL, _ audio: URL, into target: URL) async -> Bool {
        let files = FileManager.default
        // AVFoundation nhìn đuôi file để biết định dạng.
        let v = video.deletingLastPathComponent().appending(path: "all.mp4")
        let a = audio.deletingLastPathComponent().appending(path: "all.m4a")
        try? files.removeItem(at: target)
        do {
            try? files.removeItem(at: v)
            try? files.removeItem(at: a)
            try files.linkItem(at: video, to: v)
            try files.linkItem(at: audio, to: a)
            let pictures = AVURLAsset(url: v), sounds = AVURLAsset(url: a)
            let mix = AVMutableComposition()
            guard let from = try await pictures.loadTracks(withMediaType: .video).first,
                  let voice = try await sounds.loadTracks(withMediaType: .audio).first,
                  let to = mix.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
                  let toVoice = mix.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            else { return false }
            let length = try await pictures.load(.duration)
            let voiceLength = try await sounds.load(.duration)
            try to.insertTimeRange(CMTimeRange(start: .zero, duration: length), of: from, at: .zero)
            try toVoice.insertTimeRange(CMTimeRange(start: .zero, duration: min(length, voiceLength)), of: voice, at: .zero)
            guard let export = AVAssetExportSession(asset: mix, presetName: AVAssetExportPresetPassthrough) else { return false }
            export.outputURL = target
            export.outputFileType = .mp4
            await export.export()
            return export.status == .completed
        } catch {
            return false
        }
    }
}
