import Foundation

/// Nơi nhận tiếng phim và báo chữ về cho `HeardFilm`: mô hình trên máy (`Hearer`) hoặc máy chủ PikPak.
protocol FilmEar: AnyObject {
    var isWorking: Bool { get }
    func hear(_ sound: SoundReader, run id: Int, from: Int64)
    func pause()
    func close()
}

extension Hearer: FilmEar {}

/// Chỗ PikPak nhận tiếng của một phim, xin mới mỗi lượt nghe.
struct PikPakVoice: Sendable {
    let socket: URL
    let token: String
    let gcid: String
    let fileId: String
    /// "Còn 80% hạn mức", trống khi máy chủ không nói.
    let quota: String

    static func explain(_ key: String, _ text: String) -> String {
        let k = key.lowercased()
        if k.contains("vip_required") { return "Phụ đề AI này chỉ dành cho tài khoản PikPak Premium" }
        if k.contains("vip_service_unavailable") { return "Phụ đề AI của PikPak đang tạm ngừng" }
        if k.contains("quota_exceeded") { return "Đã dùng hết hạn mức Phụ đề AI của PikPak" }
        return text.isEmpty ? key : text
    }
}

/// "AI Subtitle" của PikPak (Premium): app gửi tiếng phim lên, máy chủ trả chữ kèm giờ. Nhẹ máy hơn nghe tại chỗ, đổi lại
/// tốn khoảng 115 MB mỗi giờ phim và trừ vào hạn mức tháng. Cùng giao thức với `AiSubtitle.java`.
final class PikPakEar: FilmEar, @unchecked Sendable {
    private let ask: @Sendable () async throws -> PikPakVoice
    private let report: @Sendable (Hearer.Event) -> Void
    private let told: @Sendable (String) -> Void
    private let lock = NSLock()
    private var current = -1
    private var session: Session?

    init(ask: @escaping @Sendable () async throws -> PikPakVoice, quota: @escaping @Sendable (String) -> Void,
         report: @escaping @Sendable (Hearer.Event) -> Void) {
        self.ask = ask
        self.report = report
        told = quota
    }

    /// Mạng không báo "đang bận", nên chỗ gọi tự tính giờ chờ.
    var isWorking: Bool { false }

    func hear(_ sound: SoundReader, run id: Int, from: Int64) {
        pause()
        lock.withLock { current = id }
        Task { [weak self] in
            guard let self else { return sound.stop() }
            do {
                let voice = try await ask()
                told(voice.quota)
                let new = Session(voice, sound, run: id, from: from, report)
                let isMine = lock.withLock {
                    guard current == id else { return false }
                    session = new
                    return true
                }
                if isMine { new.start() } else { sound.stop() }
            } catch {
                sound.stop()
                guard lock.withLock({ current == id }) else { return }
                if let e = error as? URLError, e.code != .badServerResponse { report(.ended(run: id, at: from)) } else {
                    var key = ""
                    if case let PikPakError.api(_, reason, _) = error { key = reason }
                    report(.failed(PikPakVoice.explain(key, errorText(error) ?? "bị ngắt")))
                }
            }
        }
    }

    func pause() {
        let old = lock.withLock { () -> Session? in
            current = -1
            defer { session = nil }
            return session
        }
        old?.stop()
    }

    func close() { pause() }

    /// Một lượt nghe, một kết nối.
    private final class Session: @unchecked Sendable {
        private let voice: PikPakVoice
        private let sound: SoundReader
        private let run: Int
        private let from: Int64
        private let report: @Sendable (Hearer.Event) -> Void
        private let link: URLSessionWebSocketTask

        private let lock = NSLock()
        private var stopped = false
        private var waiting = 0
        private var first: Int64 = -1
        private var sentTo: Int64 = -1
        /// Cộng vào giờ máy chủ trả về, khi nó đếm từ lúc mở kết nối chứ không theo giờ phim.
        private var shift: Int64?
        private var line: (start: Int64, end: Int64, text: String)?
        private var hasMore = false
        private var lastWord = Date()
        private var reported: Int64 = -1
        private var votes: [String: Int] = [:]
        private var language = ""

        init(_ voice: PikPakVoice, _ sound: SoundReader, run: Int, from: Int64, _ report: @escaping @Sendable (Hearer.Event) -> Void) {
            self.voice = voice
            self.sound = sound
            self.run = run
            self.from = from
            self.report = report
            var request = URLRequest(url: voice.socket, timeoutInterval: 20)
            request.setValue("Bearer " + voice.token, forHTTPHeaderField: "Authorization")
            link = URLSession.shared.webSocketTask(with: request)
        }

        func start() {
            link.resume()
            let media = URLComponents(url: sound.address, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "g" }?.value ?? ""
            let hello: JSONMap = [
                "type": "start", "gcid": voice.gcid, "file_id": voice.fileId,
                "media_id": media.wholeMatch(of: #/[0-9A-Fa-f]{40}/#) != nil ? media.uppercased() : voice.gcid,
                "audio_format": "pcm_s16le", "sample_rate": 16_000, "num_channels": 1,
                "enable_endpoint_detection": false, "enable_language_identification": true,
            ]
            if let data = try? JSONSerialization.data(withJSONObject: hello) { link.send(.string(String(decoding: data, as: UTF8.self))) { _ in } }
            listen()
            let thread = Thread { [self] in pump() }
            thread.name = "pikpak-ai"
            thread.start()
        }

        func stop() {
            guard take() else { return }
            sound.stop()
            link.send(.string("{\"type\":\"stop\"}")) { [link] _ in link.cancel(with: .normalClosure, reason: nil) }
        }

        /// Lần dừng đầu tiên mới trả về true.
        private func take() -> Bool {
            lock.withLock {
                defer { stopped = true }
                return !stopped
            }
        }

        private var isStopped: Bool { lock.withLock { stopped } }

        // MARK: - Gửi tiếng

        private func pump() {
            var buffer = [Int16](repeating: 0, count: 3200)
            let began = Date()
            var alive = Date()
            func keepAlive() {
                guard Date().timeIntervalSince(alive) > 5 else { return }
                alive = Date()
                link.send(.string("{\"type\":\"keepalive\"}")) { _ in }
            }
            while !isStopped {
                let (count, at) = sound.read(&buffer)
                if count == 0 {
                    if sound.isOver { return finish() }
                    keepAlive()
                    tell()
                    continue
                }
                let end = at + Int64(count) / 16
                if end < from { continue }
                if first < 0 { lock.withLock { first = at; reported = at } }
                // Máy chủ nghe theo giờ thật: chỉ gửi trước 15 giây, rồi giữ gấp rưỡi tốc độ phim.
                while !isStopped, lock.withLock({ waiting }) > 40 || Double(at - first) > Date().timeIntervalSince(began) * 1500 + 15_000 {
                    Thread.sleep(forTimeInterval: 0.1)
                    keepAlive()
                    tell()
                }
                let head = Data("{\"position_ms\":\(max(0, at))}".utf8)
                var frame = Data([UInt8(head.count >> 8), UInt8(head.count & 255)]) + head
                buffer.withUnsafeBufferPointer { frame.append(contentsOf: UnsafeRawBufferPointer(rebasing: UnsafeRawBufferPointer($0)[0..<(count * 2)])) }
                lock.withLock { waiting += 1; sentTo = end }
                link.send(.data(frame)) { [weak self] error in
                    guard let self else { return }
                    lock.withLock { self.waiting -= 1 }
                    if error != nil { broke() }
                }
                alive = Date()
                tell()
            }
        }

        /// Hết tiếng: chờ máy chủ trả nốt mấy câu cuối.
        private func finish() {
            let until = Date().addingTimeInterval(6)
            while !isStopped, Date() < until, lock.withLock({ hasMore || Date().timeIntervalSince(lastWord) < 3 }) { Thread.sleep(forTimeInterval: 0.2) }
            guard take() else { return }
            link.cancel(with: .normalClosure, reason: nil)
            sound.stop()
            let (cues, start, end) = lock.withLock { () -> ([Cue], Int64, Int64) in (cut(), reported, max(sentTo, from)) }
            if start >= 0 { report(.heard(run: run, cues, from: start, to: end)) }
            report(.ended(run: run, at: end))
        }

        private func broke() {
            guard take() else { return }
            sound.stop()
            let status = (link.response as? HTTPURLResponse)?.statusCode ?? 0
            if [401, 403].contains(status) { return report(.failed("PikPak từ chối phụ đề AI (\(status)). Tính năng này cần tài khoản Premium")) }
            // Đứt giữa chừng: nghe tiếp từ chỗ đã chắc, bằng kết nối mới.
            report(.ended(run: run, at: max(from, lock.withLock { reported })))
        }

        // MARK: - Nhận chữ

        private func listen() {
            link.receive { [weak self] result in
                guard let self, !isStopped else { return }
                switch result {
                case .failure: broke()
                case let .success(message):
                    if case let .string(text) = message, let body = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? JSONMap { take(body) }
                    listen()
                }
            }
        }

        private func take(_ body: JSONMap) {
            let type = body.text("type")
            if type == "error" || (type != "tokens" && !body.text("error").isEmpty) {
                guard take() else { return }
                sound.stop()
                link.cancel(with: .normalClosure, reason: nil)
                return report(.failed(PikPakVoice.explain(body.text("error"), body.text("error_description"))))
            }
            if type == "stop" { return broke() }
            guard type == "tokens" else { return }
            var cues: [Cue] = []
            var news = ""
            lock.withLock {
                hasMore = false
                for token in body.list("tokens") {
                    let text = token.text("text")
                    if text.isEmpty || text == "<fin>" || text == "<end>" || token.text("translation_status") == "translation" { continue }
                    lastWord = Date()
                    guard token.flag("is_final") else {
                        hasMore = true
                        continue
                    }
                    let spoken = String(token.text("language").lowercased().prefix(2))
                    if !spoken.isEmpty { votes[spoken, default: 0] += 1 }
                    cues += add(text, token)
                }
                let all = votes.values.reduce(0, +)
                if all >= 12, let top = votes.max(by: { $0.value < $1.value }), top.value * 10 >= all * 7, top.key != language {
                    language = top.key
                    news = top.key
                }
            }
            if !news.isEmpty { report(.language(news)) }
            tell(cues)
        }

        /// Ghép các mảnh chữ thành câu. Gọi khi đang giữ khoá.
        private func add(_ text: String, _ token: JSONMap) -> [Cue] {
            var out: [Cue] = []
            var start = token["start_ms"] == nil ? line?.end ?? sentTo - 1500 : token.number("start_ms")
            var end = token["end_ms"] == nil ? start + 400 : token.number("end_ms")
            if token["start_ms"] != nil {
                if shift == nil {
                    // Giờ nằm ngoài đoạn đã gửi mà vừa với đồng hồ đếm từ 0: máy chủ đếm riêng.
                    let isFilmTime = start >= first - 2000 && start <= sentTo + 2000
                    shift = !isFilmTime && start <= sentTo - first + 2000 ? first : 0
                }
                start += shift ?? 0
                end += shift ?? 0
            }
            if let had = line, start - had.end > 700 || had.text.count > 60 || Self.endsSentence(had.text) { out += cut() }
            if var had = line {
                had.text += text
                had.end = max(had.end, end)
                line = had
            } else {
                line = (start, max(end, start + 200), text)
            }
            return out
        }

        private func cut() -> [Cue] {
            guard let had = line else { return [] }
            line = nil
            return SpeechText.cues(HeardWords.tidy(had.text), from: had.start, to: had.end)
        }

        private static func endsSentence(_ text: String) -> Bool {
            text.trimmingCharacters(in: .whitespaces).last.map { ".?!。？！…".contains($0) } ?? false
        }

        /// Báo phần đã chắc. Im lặng cũng là đã nghe: chữ về chậm nhất vài giây sau tiếng.
        private func tell(_ ready: [Cue] = []) {
            let part = lock.withLock { () -> ([Cue], Int64, Int64)? in
                guard reported >= 0 else { return nil }
                var cues = ready
                if let had = line, !hasMore, Self.endsSentence(had.text) || Date().timeIntervalSince(lastWord) > 2 { cues += cut() }
                var sure = cues.map(\.end).max() ?? reported
                if line == nil && !hasMore && Date().timeIntervalSince(lastWord) > 4 { sure = max(sure, sentTo - 6000) }
                if let had = line { sure = min(max(sure, reported), max(reported, had.start)) }
                guard !cues.isEmpty || sure > reported + 1500 else { return nil }
                let start = reported
                reported = max(reported, sure)
                return (cues, start, reported)
            }
            if let part { report(.heard(run: run, part.0, from: part.1, to: part.2)) }
        }
    }
}
