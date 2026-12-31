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
    struct Result: Sendable {
        let file: URL
        let ext: String
        /// Tiếng riêng không ghép được vào hình: cất cạnh file phim, trình phát tự mở kèm.
        let audio: URL?
        /// Số mẩu máy chủ không còn, phải bỏ qua.
        var missing = 0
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
                    meter: DownloadMeter, workers: Int = 6) async throws -> Result {
        let picture = try await load(url, headers)
        let sound: (list: HLSSegments, url: URL)?
        if let audio { sound = (list: try await load(audio, headers), url: audio) } else { sound = nil }
        meter.change { $0.totalPieces = picture.pieces.count + (sound?.list.pieces.count ?? 0) }

        let (video, lost) = try await grab(picture, from: url, headers, folder.appending(path: "video"), meter, workers)
        let joined = folder.appending(path: "joined.mp4")
        guard let sound else {
            if !picture.isMP4, try await Remux.toMP4(video, audio: nil, into: joined, meter: meter) {
                return Result(file: joined, ext: "mp4", audio: nil, missing: lost)
            }
            return Result(file: video, ext: picture.isMP4 ? "mp4" : "ts", audio: nil, missing: lost)
        }
        let (track, quiet) = try await grab(sound.list, from: sound.url, headers, folder.appending(path: "audio"), meter, workers)
        let missing = lost + quiet

        meter.change { $0.note = "Đang ghép hình với tiếng" }
        if picture.isMP4 && sound.list.isMP4 {
            if await combine(video, track, into: joined) { return Result(file: joined, ext: "mp4", audio: nil, missing: missing) }
        } else if !picture.isMP4 && !sound.list.isMP4, try await Remux.toMP4(video, audio: track, into: joined, meter: meter) {
            return Result(file: joined, ext: "mp4", audio: nil, missing: missing)
        }
        return Result(file: video, ext: picture.isMP4 ? "mp4" : "ts", audio: track, missing: missing)
    }

    /// Tải một danh sách; kèm địa chỉ cuối cùng để tính link bên trong.
    static func text(_ url: URL, _ headers: [String: String]) async throws -> (String, URL) {
        if url.isFileURL { return (try SavedPlaylist.read(url), url) }
        let (data, response) = try await DownloadNet.session(for: url, headers).data(for: DownloadNet.request(url, headers))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw DownloadNet.refusal(status) }
        return (String(decoding: data, as: UTF8.self), response.url ?? url)
    }

    fileprivate static func load(_ url: URL, _ headers: [String: String]) async throws -> HLSSegments {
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
        /// Địa chỉ mẩu đầu tiên của lần tải trước: khác đi là link mới, phải xem có đúng phim cũ không.
        var mark: String?
    }

    /// Danh sách đang dùng cho một lượt tải. Mẩu bị từ chối thì hỏi lại danh sách để lấy địa chỉ mới,
    /// vẫn không được thì ghi là thiếu và đi tiếp; thiếu nhiều nghĩa là link đã hết hạn.
    private actor Book {
        private(set) var list: HLSSegments
        private(set) var missing = 0
        /// Tăng mỗi lần có danh sách mới.
        private(set) var edition = 0
        private let url: URL
        private let headers: [String: String]
        private var renewing: Task<HLSSegments?, Never>?
        private var got = 0
        /// Lần hỏi danh sách gần nhất đã tải được bao nhiêu mẩu.
        private var gotAtRenewal = -1
        private var missesInRow = 0
        /// Mẩu máy chủ chưa trả, để dành hỏi lại sau.
        private(set) var later: [Int] = []
        private(set) var refusal: DownloadRefused?
        /// Vừa hỏi danh sách mà địa chỉ y như cũ: nửa phút sau mới hỏi nữa.
        private var restUntil = Date.distantPast

        init(_ list: HLSSegments, url: URL, headers: [String: String]) {
            self.list = list
            self.url = url
            self.headers = headers
        }

        func piece(_ i: Int) -> (piece: HLSSegments.Piece, edition: Int) { (list.pieces[i], edition) }

        private var bytes: Int64 = 0

        /// Trả về số byte còn phải tải, ước theo các mẩu đã về; `nil` là lần này khỏi xem chỗ trống. `total`: số mẩu lượt này phải tải.
        func arrived(_ size: Int, of total: Int) -> Int64? {
            got += 1
            bytes += Int64(size)
            missesInRow = 0
            guard got == 20 || got % 100 == 0 else { return nil }
            return bytes / Int64(got) * Int64(max(0, total - got))
        }

        /// Có danh sách mới hơn bản `seen` không; chưa có thì đi hỏi, nhiều luồng cùng chờ một lần hỏi.
        func renewed(after seen: Int) async -> Bool {
            if edition > seen { return true }
            if renewing == nil && Date() < restUntil { return false }
            // Danh sách chép trên máy thì không có bản mới. Hỏi rồi mà chưa tải thêm được mẩu nào thì thôi.
            if renewing == nil {
                guard !url.isFileURL, got > gotAtRenewal else { return false }
                gotAtRenewal = got
                let url = url, headers = headers
                renewing = Task { try? await HLSDownload.load(url, headers) }
            }
            let new = await renewing?.value
            renewing = nil
            if edition > seen { return true }
            // Số mẩu khác thì không ghép vào phần đang dở được.
            guard let new, new.pieces.count == list.pieces.count,
                  zip(new.pieces, list.pieces).contains(where: { $0.url != $1.url }) else {
                restUntil = Date().addingTimeInterval(30)
                return false
            }
            list = new
            edition += 1
            return true
        }

        /// Máy chủ từ chối một mẩu. Có kho phim trả 404 lúc có lúc không, lát sau hỏi lại thì được: để dành, đi tiếp mẩu khác.
        /// Hỏng liền bảy mẩu thì xem link còn sống không; danh sách cũng bị từ chối, hoặc là bản chép không hỏi lại được, thì báo hết hạn.
        func postpone(_ i: Int, _ error: DownloadRefused) async throws {
            later.append(i)
            refusal = error
            missesInRow += 1
            guard missesInRow > 6 else { return }
            guard !url.isFileURL, (try? await HLSDownload.load(url, headers)) != nil else { throw error }
            missesInRow = 0
        }

        /// Trước mỗi vòng hỏi lại: lấy danh sách mới, địa chỉ có đổi thì dùng địa chỉ mới.
        func refresh() async {
            guard !url.isFileURL, let new = try? await HLSDownload.load(url, headers), new.pieces.count == list.pieces.count else { return }
            list = new
            edition += 1
        }

        /// Hỏi lại hết các vòng vẫn thiếu.
        func lost(_ count: Int) throws {
            missing = count
            if count > max(3, list.pieces.count / 20) { throw refusal ?? DownloadRefused("Máy chủ không còn \(count) đoạn phim.", status: 404) }
        }
    }

    /// Link mới có đúng là phim đang tải dở không: tải lại một mẩu đã có rồi so.
    private static func isSame(_ list: HLSSegments, _ headers: [String: String], have index: Int, at file: URL) async throws -> Bool {
        try await piece(list.pieces[index], headers, Keys(), again: 2) == (try? Data(contentsOf: file))
    }

    /// Link vừa bắt lại có đúng là phim đang tải dở trong `folder` không: cùng số mẩu, và một mẩu đã có giống hệt.
    static func matches(_ url: URL, _ headers: [String: String], folder: URL) async -> Bool {
        let home = folder.appending(path: "video")
        guard let old = (try? Data(contentsOf: home.appending(path: "joined.json"))).flatMap({ try? JSONDecoder().decode(Joined.self, from: $0) }),
              let list = try? await load(url, headers), list.pieces.count == old.total else { return false }
        for i in old.count..<old.total {
            let file = home.appending(path: String(format: "p%06d", i))
            guard FileManager.default.fileExists(atPath: file.path) else { continue }
            return (try? await isSame(list, headers, have: i, at: file)) == true
        }
        // Chưa có mẩu nào để so.
        return false
    }

    private static func grab(_ list: HLSSegments, from url: URL, _ headers: [String: String], _ home: URL,
                             _ meter: DownloadMeter, _ workers: Int) async throws -> (file: URL, missing: Int) {
        let files = FileManager.default
        let stateFile = home.appending(path: "joined.json")
        let out = home.appending(path: "all.bin")
        var joined = (try? Data(contentsOf: stateFile)).flatMap { try? JSONDecoder().decode(Joined.self, from: $0) }
        let mark = list.pieces[0].url.absoluteString
        if let old = joined, old.total == list.pieces.count, old.mark != mark {
            let spare = (old.count..<old.total).first {
                files.fileExists(atPath: home.appending(path: String(format: "p%06d", $0)).path)
            }
            if let spare, try await !isSame(list, headers, have: spare, at: home.appending(path: String(format: "p%06d", spare))) {
                joined = nil
            }
        }
        if joined?.total != list.pieces.count {
            // Lần đầu, hoặc trang đã đổi danh sách: bỏ mẩu cũ, trộn vào sẽ hỏng phim.
            try? files.removeItem(at: home)
            joined = Joined(total: list.pieces.count)
            try files.createDirectory(at: home, withIntermediateDirectories: true)
        }
        if joined?.mark != mark {
            joined?.mark = mark
            try JSONEncoder().encode(joined).write(to: stateFile, options: .atomic)
        }
        var progress = joined ?? Joined(total: list.pieces.count)
        @Sendable func place(_ i: Int) -> URL { home.appending(path: String(format: "p%06d", i)) }

        var have = progress.count
        var bytes = Int64(progress.length)
        for i in progress.count..<list.pieces.count {
            if let size = try? files.attributesOfItem(atPath: place(i).path)[.size] as? NSNumber {
                have += 1
                bytes += size.int64Value
            }
        }
        meter.change { $0.pieces += have; $0.bytes += bytes }

        let wanted = list.pieces.count - have
        try FileDownload.checkSpace(0)

        let queue = Queue(count: list.pieces.count)
        // Phần đầu fMP4 lấy trước tiên: để tới lúc nối thì link có khi đã hết hạn.
        func opening(_ i: Int) -> URL { home.appending(path: String(format: "s%06d", i)) }
        let openings = Set(list.pieces.indices.filter { list.pieces[$0].start != nil && ($0 == 0 || list.pieces[$0].start != list.pieces[$0 - 1].start) })
        for i in openings.sorted() where i >= progress.count && !files.fileExists(atPath: opening(i).path) {
            guard let start = list.pieces[i].start else { continue }
            try await DownloadNet.piece(start.url, headers, range: start.range, again: 2).write(to: opening(i), options: .atomic)
        }

        let keys = Keys()
        let book = Book(list, url: url, headers: headers)
        let skip = progress.count
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<workers {
                group.addTask {
                    while let i = await queue.take() {
                        let target = home.appending(path: String(format: "p%06d", i))
                        if i < skip || FileManager.default.fileExists(atPath: target.path) { continue }
                        var data: Data?
                        var renewals = 0
                        while true {
                            let (one, edition) = await book.piece(i)
                            do {
                                data = try await piece(one, headers, keys)
                                break
                            } catch let error as DownloadRefused where error.isGone {
                                renewals += 1
                                if renewals < 3, await book.renewed(after: edition) { continue }
                                try await book.postpone(i, error)
                                break
                            }
                        }
                        guard let data else { continue }
                        try data.write(to: target, options: .atomic)
                        if let need = await book.arrived(data.count, of: wanted) { try FileDownload.checkSpace(need) }
                        let count = Int64(data.count)
                        meter.change { $0.pieces += 1; $0.bytes += count }
                    }
                }
            }
            try await group.waitForAll()
        }

        let left = try await askAgain(await book.later, book, headers, keys, meter, place)
        try await book.lost(left)
        meter.change { $0.pieces += left; $0.note = nil }

        let missing = await book.missing
        if missing > 0 {
            // Hết hạn đúng lúc gần xong cũng trông như thiếu vài mẩu: hỏi lại một mẩu đã có, nó cũng mất thì là hết hạn.
            if let sure = (progress.count..<list.pieces.count).first(where: { files.fileExists(atPath: place($0).path) }) {
                _ = try await piece(await book.piece(sure).piece, headers, keys, again: 2)
            }
        }

        meter.change { $0.note = "Đang nối các mẩu" }
        if !files.fileExists(atPath: out.path) { files.createFile(atPath: out.path, contents: nil) }
        let handle = try FileHandle(forWritingTo: out)
        defer { try? handle.close() }
        try handle.truncate(atOffset: progress.length)
        try handle.seekToEnd()
        for i in progress.count..<list.pieces.count {
            try Task.checkCancellation()
            if openings.contains(i) { try handle.write(contentsOf: try Data(contentsOf: opening(i))) }
            // Mẩu máy chủ không còn: bỏ qua, phim nhảy một đoạn ngắn ở đó.
            if files.fileExists(atPath: place(i).path) { try handle.write(contentsOf: try Data(contentsOf: place(i))) }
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
        return (out, missing)
    }

    /// Chờ bao nhiêu giây trước mỗi vòng hỏi lại, cả thảy khoảng sáu phút. Bài thử đặt ngắn lại.
    nonisolated(unsafe) static var rounds: [Double] = [10, 20, 40, 60, 90, 120]

    /// Hỏi lại các mẩu để dành theo vòng, như bản Android. Vòng cuối còn lấy thêm được thì cho thêm vòng nữa. Trả về số mẩu vẫn thiếu.
    private static func askAgain(_ first: [Int], _ book: Book, _ headers: [String: String], _ keys: Keys, _ meter: DownloadMeter,
                                 _ place: @escaping @Sendable (Int) -> URL) async throws -> Int {
        var left = first, turn = 0, gained = true
        while !left.isEmpty, turn < rounds.count || (gained && turn < rounds.count * 2) {
            let wait = rounds[min(turn, rounds.count - 1)], count = left.count, shown = turn + 1
            for second in stride(from: wait, to: 0, by: -1) {
                meter.change { $0.note = "Còn \(count) đoạn máy chủ chưa trả, hỏi lại sau \(Int(second)) giây (lần \(shown))" }
                try await Task.sleep(for: .seconds(min(1, second)))
            }
            meter.change { $0.note = "Đang hỏi lại \(count) đoạn máy chủ chưa trả" }
            await book.refresh()
            let queue = Queue(count: left.count), asked = left
            let got = try await withThrowingTaskGroup(of: Set<Int>.self) { group in
                for _ in 0..<3 {
                    group.addTask {
                        var mine = Set<Int>()
                        while let n = await queue.take() {
                            let i = asked[n], one = await book.piece(i).piece
                            guard let data = try await eitherWay(one, headers, keys) else { continue }
                            try data.write(to: place(i), options: .atomic)
                            mine.insert(i)
                            let size = Int64(data.count)
                            meter.change { $0.pieces += 1; $0.bytes += size }
                        }
                        return mine
                    }
                }
                return try await group.reduce(into: Set<Int>()) { $0.formUnion($1) }
            }
            left.removeAll { got.contains($0) }
            gained = !got.isEmpty
            turn += 1
        }
        return left.count
    }

    /// Hỏi có ghi tên trang, bị từ chối thì hỏi lại không ghi. `nil` là vẫn chưa có.
    private static func eitherWay(_ one: HLSSegments.Piece, _ headers: [String: String], _ keys: Keys) async throws -> Data? {
        var bare = headers
        bare["Referer"] = nil
        bare["Origin"] = nil
        for way in bare == headers ? [headers] : [headers, bare] {
            do { return try await piece(one, way, keys) } catch let error as DownloadRefused where error.isGone { continue }
        }
        return nil
    }

    static func piece(_ p: HLSSegments.Piece, _ headers: [String: String], _ keys: Keys, again: Int = 0) async throws -> Data {
        var data = try await DownloadNet.piece(p.url, headers, range: p.range, again: again)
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
