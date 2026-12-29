import Foundation

/// Nơi nhận tiếng phim và báo chữ về cho `HeardFilm`: mô hình trên máy (`Hearer`) hoặc máy chủ PikPak.
protocol FilmEar: AnyObject {
    var isWorking: Bool { get }
    func hear(_ sound: SoundReader, run id: Int, from: Int64)
    func pause()
    func close()
    /// Phim đang ở đâu, để không gửi tiếng đi quá xa.
    func follow(_ place: Int64)
}

extension FilmEar {
    func follow(_ place: Int64) {}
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
    /// Xin máy chủ dịch luôn sang tiếng Việt.
    private let translates: Bool

    init(translates: Bool, ask: @escaping @Sendable () async throws -> PikPakVoice, quota: @escaping @Sendable (String) -> Void,
         report: @escaping @Sendable (Hearer.Event) -> Void) {
        self.translates = translates
        self.ask = ask
        self.report = report
        told = quota
    }

    /// Đang đợi phim chạy tới thì im lặng là bình thường. Còn mạng không báo "đang bận", nên chỗ gọi tự tính giờ chờ.
    var isWorking: Bool { lock.withLock { session }?.isHolding ?? false }

    func follow(_ place: Int64) { lock.withLock { session }?.follow(place) }

    func hear(_ sound: SoundReader, run id: Int, from: Int64) {
        pause()
        lock.withLock { current = id }
        Task { [weak self] in
            guard let self else { return sound.stop() }
            do {
                let voice = try await ask()
                PikPakTrace.shared.mark(.node)
                told(voice.quota)
                let new = Session(voice, sound, translates: translates, run: id, from: from, report)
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
        private var place: Int64
        private var holds = false
        private var first: Int64 = -1
        private var sentTo: Int64 = -1
        /// Cộng vào giờ máy chủ trả về, khi nó đếm từ lúc mở kết nối chứ không theo giờ phim.
        private var shift: Int64?
        private var line: (start: Int64, end: Int64, text: String)?
        /// Có khi máy chủ dịch luôn: dùng thay cho `line`.
        private var pairs: PairedLines?
        private let translates: Bool
        /// Chữ dịch chưa chốt và giờ của nó: hiện luôn như Android, tin sau tới thì thay.
        private var pendingVi = ""
        private var pendingAt: Int64 = 0
        private var draft: [Cue] = []
        private var lastHeard = Date()
        private var lastVi = Date()
        private var hasMore = false
        private var lastWord = Date()
        private var reported: Int64 = -1
        private var votes: [String: Int] = [:]
        private var language = ""

        init(_ voice: PikPakVoice, _ sound: SoundReader, translates: Bool, run: Int, from: Int64, _ report: @escaping @Sendable (Hearer.Event) -> Void) {
            self.voice = voice
            self.sound = sound
            self.run = run
            self.from = from
            place = from
            self.report = report
            pairs = translates ? PairedLines() : nil
            self.translates = translates
            var request = URLRequest(url: voice.socket, timeoutInterval: 20)
            request.setValue("Bearer " + voice.token, forHTTPHeaderField: "Authorization")
            link = URLSession.shared.webSocketTask(with: request)
        }

        func start() {
            link.resume()
            let media = URLComponents(url: sound.address, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "g" }?.value ?? ""
            var hello: JSONMap = [
                "type": "start", "gcid": voice.gcid, "file_id": voice.fileId,
                "media_id": media.wholeMatch(of: #/[0-9A-Fa-f]{40}/#) != nil ? media.uppercased() : voice.gcid,
                "audio_format": "pcm_s16le", "sample_rate": 16_000, "num_channels": 1,
                "enable_endpoint_detection": false, "enable_language_identification": true,
            ]
            if pairs != nil { hello["target_language"] = "vi" }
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
        var isHolding: Bool { lock.withLock { holds } }
        func follow(_ now: Int64) { lock.withLock { place = now } }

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
            var budget = Double(from), clock = Date(), lastAudio = Date()
            /// Được gửi tới đâu. Có dịch: đi trước phim tối đa 15 giây, đầy dần gấp đôi tốc độ phim chứ không dồn một cục, vì
            /// có lúc máy chủ tính giờ câu theo lượng tiếng nhận được, dồn cục thì chữ lệch giờ.
            func limit() -> Double {
                guard translates else { return Double(max(first, 0)) + Date().timeIntervalSince(began) * 1500 + 15_000 }
                let now = Date(), film = Double(lock.withLock { place })
                budget = min(max(budget + now.timeIntervalSince(clock) * 2000, film), film + 15_000)
                clock = now
                return budget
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
                while !isStopped, lock.withLock({ waiting }) > 40 || Double(at) > limit() {
                    lock.withLock { holds = translates && at > place + 14_000 }
                    Thread.sleep(forTimeInterval: 0.1)
                    keepAlive()
                    tell()
                }
                lock.withLock { holds = false }
                // Im quá 30 giây thì máy chủ tự tạm dừng, phải gọi lại nó mới nhận tiếng.
                if Date().timeIntervalSince(lastAudio) > 25 { link.send(.string("{\"type\":\"resume\"}")) { _ in } }
                lastAudio = Date()
                let head = Data("{\"position_ms\":\(max(0, at))}".utf8)
                var frame = Data([UInt8(head.count >> 8), UInt8(head.count & 255)]) + head
                buffer.withUnsafeBufferPointer { frame.append(contentsOf: UnsafeRawBufferPointer(rebasing: UnsafeRawBufferPointer($0)[0..<(count * 2)])) }
                lock.withLock { waiting += 1; sentTo = end }
                PikPakTrace.shared.mark(.sent)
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
            link.send(.string("{\"type\":\"finalize\"}")) { _ in }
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
                    PikPakTrace.shared.mark(.open)
                    if case let .string(text) = message, let body = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? JSONMap { take(body) }
                    listen()
                }
            }
        }

        private func take(_ body: JSONMap) {
            let type = body.text("type")
            PikPakTrace.shared.message(type)
            if type == "error" || (type != "tokens" && !body.text("error").isEmpty) {
                guard take() else { return }
                sound.stop()
                link.cancel(with: .normalClosure, reason: nil)
                return report(.failed(PikPakVoice.explain(body.text("error"), body.text("error_description"))))
            }
            if type == "stop" { return broke() }
            guard type == "tokens" else { return PikPakTrace.shared.shape("tin " + type, body) }
            PikPakTrace.shared.shape("tin chữ", body)
            if let one = body.list("tokens").first { PikPakTrace.shared.shape("mảnh chữ", one) }
            var cues: [Cue] = []
            var news = ""
            lock.withLock {
                hasMore = false
                pendingVi = ""
                var count = 0, saidAt: Int64?
                for token in body.list("tokens") {
                    let text = token.text("text")
                    // Xin dịch thì máy chủ gửi thẳng bản dịch, thường không ghi `translation_status`. Chỉ mảnh ghi rõ "original"
                    // mới là lời gốc; coi ngược lại là ngồi chờ bản dịch mãi (lỗi của Bản 17, 18).
                    let status = token.text("translation_status"), isDone = translates ? status != "original" : status == "translation"
                    if text.isEmpty || text == "<fin>" || text == "<end>" || (isDone && pairs == nil) { continue }
                    lastWord = Date()
                    let isFinal = token.flag("is_final"), isTimed = token["start_ms"] != nil
                    PikPakTrace.shared.token(isVi: isDone, isFinal: isFinal, isTimed: isTimed)
                    if isFinal {
                        count += 1
                        if isTimed && saidAt == nil { saidAt = time(token).start }
                    }
                    guard isFinal else {
                        hasMore = true
                        if isDone {
                            if pendingVi.isEmpty { pendingAt = isTimed && shift != nil ? token.number("start_ms") + (shift ?? 0) : max(reported, sentTo - 3000) }
                            pendingVi += text
                        }
                        continue
                    }
                    if isDone {
                        lastVi = Date()
                        let place = isTimed ? time(token) : nil
                        cues += pairs?.translate(text, at: place?.start ?? max(reported, sentTo - 3000), until: token["end_ms"] == nil ? nil : place?.end) ?? []
                        continue
                    }
                    lastHeard = Date()
                    let spoken = String(token.text("language").lowercased().prefix(2))
                    if !spoken.isEmpty { votes[spoken, default: 0] += 1 }
                    cues += add(text, token)
                }
                // Mỗi tin là một câu trọn. Tin chỉ một hai mảnh mà chưa hết câu thì để ghép thêm, trong lúc đó vẫn hiện.
                if let now = pairs, now.isAlone, !hasMore, count >= 3 || now.isSettled { cues += cut() }
                if count > 0 { PikPakTrace.shared.line(sent: saidAt.map { sentTo - $0 }, film: saidAt.map { place - $0 }, at: saidAt) }
                let all = votes.values.reduce(0, +)
                if all >= 12, let top = votes.max(by: { $0.value < $1.value }), top.value * 10 >= all * 7, top.key != language {
                    language = top.key
                    news = top.key
                }
            }
            if !news.isEmpty { report(.language(news)) }
            tell(cues)
        }

        /// Giờ của một mảnh chữ, tính theo phim. Gọi khi đang giữ khoá.
        private func time(_ token: JSONMap) -> (start: Int64, end: Int64) {
            var start = token["start_ms"] == nil ? line?.end ?? pairs?.end ?? sentTo - 1500 : token.number("start_ms")
            var end = token["end_ms"] == nil ? start + 400 : token.number("end_ms")
            if token["start_ms"] != nil {
                if shift == nil {
                    // Giờ nằm ngoài đoạn đã gửi mà vừa với đồng hồ đếm từ 0: máy chủ đếm riêng.
                    let isFilmTime = start >= first - 2000 && start <= sentTo + 2000
                    shift = !isFilmTime && start <= sentTo - first + 2000 ? first : 0
                    PikPakTrace.shared.clock(shift ?? 0)
                }
                start += shift ?? 0
                end += shift ?? 0
            }
            return (start, end)
        }

        /// Ghép các mảnh chữ thành câu. Gọi khi đang giữ khoá.
        private func add(_ text: String, _ token: JSONMap) -> [Cue] {
            let (start, end) = time(token)
            if pairs != nil { return pairs?.hear(text, start, end) ?? [] }
            var out: [Cue] = []
            if let had = line, start - had.end > 700 || had.text.count > 60 || PairedLines.endsSentence(had.text) { out += cut() }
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
            if pairs != nil { return pairs?.cut() ?? [] }
            guard let had = line else { return [] }
            line = nil
            return SpeechText.cues(HeardWords.tidy(had.text), from: had.start, to: had.end)
        }

        /// Câu đang ghép đã đủ chưa. Có dịch thì chờ bản dịch của nó tới, lâu quá mới thôi. Đừng xét `hasMore` ở phần dịch:
        /// phim nói liên tục thì tin nào cũng có chữ gốc chưa chốt của câu sau, đợi hết là đợi mãi.
        private var isReady: Bool {
            if let pairs {
                guard pairs.start != nil, pendingVi.isEmpty else { return false }
                let sinceVi = Date().timeIntervalSince(lastVi), sinceWord = Date().timeIntervalSince(max(lastVi, lastHeard))
                return pairs.isSettled ? sinceVi > (pairs.isBehind ? 4 : 1.5) : sinceWord > (pairs.isTranslated ? 4 : 8)
            }
            return !hasMore && (line.map { PairedLines.endsSentence($0.text) || Date().timeIntervalSince(lastWord) > 2 } ?? false)
        }

        /// Báo phần đã chắc. Im lặng cũng là đã nghe: chữ về chậm nhất vài giây sau tiếng.
        private func tell(_ ready: [Cue] = []) {
            let (part, news) = lock.withLock { () -> (([Cue], Int64, Int64)?, [Cue]?) in
                guard reported >= 0 else { return (nil, nil) }
                var cues = ready
                if isReady { cues += cut() }
                let now = pairs?.draft(pendingVi, at: pendingAt) ?? []
                let news = now == draft ? nil : now
                draft = now
                var sure = cues.map(\.end).max() ?? reported
                let open = line?.start ?? pairs?.start
                if open == nil && !hasMore && Date().timeIntervalSince(lastWord) > 4 { sure = max(sure, sentTo - 6000) }
                // Chữ gốc về đúng thứ tự, nên trước khúc đang mở là đã nghe hết.
                if let open { sure = pairs != nil ? max(reported, open) : min(max(sure, reported), max(reported, open)) }
                // Phim đã có người nghe rồi thì máy chủ trả luôn câu của mấy phút tới; phần chưa gửi tiếng thì chưa chắc đủ câu.
                sure = min(sure, max(reported, sentTo))
                guard !cues.isEmpty || sure > reported + 1500 else { return (nil, news) }
                let start = reported
                reported = max(reported, sure)
                return ((cues, start, reported), news)
            }
            if let part {
                if !part.0.isEmpty { PikPakTrace.shared.cut(part.0.count) }
                report(.heard(run: run, part.0, from: part.1, to: part.2))
            }
            if let news { report(.draft(run: run, news)) }
        }
    }
}
