import AVFoundation
import Foundation
import NaturalLanguage
import Speech

/// Bộ nghe có sẵn của iPhone (iOS 26 trở lên): chạy trên máy, không gửi tiếng đi đâu, không tính lượt.
/// Mô hình do iOS tải và giữ chung cho mọi app. Không tự nhận ra tiếng, phải bảo trước phim nói tiếng gì.
enum AppleSpeech {
    static var isOn: Bool {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { return true }
        #endif
        return false
    }

    private static let key = "ai.appleTieng", newKey = "ai.appleTiengMoi", oldKey = "ai.appleTiengCu"

    /// Các tiếng iPhone này nghe được, do iOS báo (`load`), tiếng hay dùng đứng trước. Chưa hỏi xong thì tạm năm tiếng chắc có.
    static var languages: [String] {
        let all = (UserDefaults.standard.stringArray(forKey: newKey) ?? []) + (UserDefaults.standard.stringArray(forKey: oldKey) ?? [])
        return all.isEmpty ? ["ja", "zh", "yue", "ko", "en"] : order(all)
    }

    static func order(_ codes: [String]) -> [String] {
        let first = ["ja", "zh", "yue", "ko", "en", "vi"], all = Set(codes)
        return first.filter(all.contains) + all.subtracting(first).sorted { HeardFilm.name(of: $0).localizedCompare(HeardFilm.name(of: $1)) == .orderedAscending }
    }

    /// "zh-HK" là tiếng Quảng Đông với bộ nghe của Apple.
    static func code(_ locale: Locale) -> String? {
        guard let code = locale.language.languageCode?.identifier else { return nil }
        if code == "zh" || code == "cmn" { return locale.region?.identifier == "HK" ? "yue" : "zh" }
        return code
    }

    /// Hỏi iOS máy này nghe được tiếng nào: bộ nghe mới trước, tiếng nào nó không có thì dùng bộ đọc chính tả. Gọi lúc mở app,
    /// vì iOS cập nhật hay thêm tiếng.
    static func load() async {
        #if compiler(>=6.2)
        guard #available(iOS 26.0, *) else { return }
        let new = SpeechTranscriber.isAvailable ? await SpeechTranscriber.supportedLocales.compactMap(code) : []
        let old = await DictationTranscriber.supportedLocales.compactMap(code)
        guard !new.isEmpty || !old.isEmpty else { return }
        UserDefaults.standard.set(order(new), forKey: newKey)
        UserDefaults.standard.set(order(old.filter { !new.contains($0) }), forKey: oldKey)
        #endif
    }

    static var summary: String {
        func list(_ key: String) -> String { (UserDefaults.standard.stringArray(forKey: key) ?? []).joined(separator: " ") }
        return "bộ nghe mới: \(list(newKey)); bộ đọc chính tả thêm: \(list(oldKey))"
    }

    /// Tiếng phim anh chọn lần gần nhất.
    static var last: String {
        get { UserDefaults.standard.string(forKey: key).flatMap { languages.contains($0) ? $0 : nil } ?? "ja" }
        set { if languages.contains(newValue) { UserDefaults.standard.set(newValue, forKey: key) } }
    }

    static func locales(_ language: String) -> [String] {
        switch language {
        case "zh": return ["zh-CN", "zh-TW"]
        case "yue": return ["yue-CN", "zh-HK"]
        case "ko": return ["ko-KR"]
        case "en": return ["en-US", "en-GB"]
        case "ja": return ["ja-JP"]
        case "es": return ["es-ES", "es-MX", "es"]
        case "pt": return ["pt-BR", "pt-PT", "pt"]
        case "fr": return ["fr-FR", "fr"]
        case "de": return ["de-DE", "de"]
        default: return [language]
        }
    }

    static func ear(_ language: String, told: @escaping @Sendable (String) -> Void, report: @escaping @Sendable (Hearer.Event) -> Void) -> FilmEar? {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { return AppleEar(language, told: told, report: report) }
        #endif
        return nil
    }

    struct Piece {
        let text: String
        let start: Int64
        let end: Int64
    }

    /// Ghép các mẩu chữ có giờ thành dòng: hết câu, nghỉ lâu hoặc quá dài thì sang dòng, nhưng không cắt giữa một từ.
    /// Bộ nghe trả chữ theo từng khúc, có khi khúc này kết thúc giữa từ của khúc sau, nên câu dở được giữ lại chờ khúc kế.
    struct Joiner {
        let language: String
        private(set) var held: [Piece] = []

        init(language: String) { self.language = language }

        private var isDense: Bool { ["ja", "zh", "yue", "th", "lo", "km", "my"].contains(language) }
        private static func text(_ pieces: some Sequence<Piece>) -> String { pieces.map(\.text).joined() }

        mutating func add(_ new: [Piece]) -> [Cue] {
            held += new
            return cut()
        }

        /// Không còn chữ nào nối tiếp nữa: đưa nốt câu dở ra.
        mutating func flush() -> [Cue] {
            let out = cut() + line(held)
            held = []
            return Self.apart(out)
        }

        private mutating func cut() -> [Cue] {
            let most = isDense ? 34 : 84, least = isDense ? 14 : 40
            let words = starts()
            var out: [Cue] = [], from = 0, i = 0
            while i < held.count {
                let now = held[from..<i], blank = held[i].text.allSatisfy(\.isWhitespace)
                guard now.contains(where: { !$0.text.allSatisfy(\.isWhitespace) }), !blank else {
                    i += 1
                    continue
                }
                let text = Self.text(now), gap = held[i].start - held[i - 1].end
                let comma = text.last.map { "、，,".contains($0) } ?? false
                if PairedLines.endsSentence(text) || gap > 2500 || (gap > 900 && words.contains(i)) || (text.count >= least && comma) {
                    out += line(now)
                    from = i
                } else if text.count + held[i].text.count > most || held[i].end - held[from].start > 9000 {
                    // Quá dài: cắt ở chỗ nghỉ lâu nhất giữa hai từ, ưu tiên chỗ từ sau bắt đầu bằng chữ Hán hay Katakana.
                    var size = 0, best: (at: Int, score: Int64)?
                    for k in from...i {
                        if k > from, words.contains(k), size >= least / 2 {
                            let score = max(0, held[k].start - held[k - 1].end) + (isDense && startsLow(held[k].text) ? 0 : 400) + Int64(size)
                            if score >= best?.score ?? 0 { best = (k, score) }
                        }
                        size += held[k].text.count
                    }
                    // Chưa có chỗ cắt nào thì chờ thêm vài chữ, đừng chờ mãi.
                    if let at = best?.at ?? (text.count > most * 2 ? i : nil) {
                        out += line(held[from..<at])
                        from = at
                        i = max(i, at + 1)
                        continue
                    }
                }
                i += 1
            }
            if from < held.count, PairedLines.endsSentence(Self.text(held[from...])) {
                out += line(held[from...])
                from = held.count
            }
            held.removeFirst(from)
            return Self.apart(out)
        }

        /// Chỗ mẩu chữ trùng với đầu một từ.
        private func starts() -> Set<Int> {
            let text = Self.text(held)
            var edges: Set<Int> = [], at = 0
            let tokens = NLTokenizer(unit: .word)
            tokens.string = text
            tokens.setLanguage(["zh": .simplifiedChinese, "yue": .traditionalChinese][language] ?? NLLanguage(rawValue: language))
            tokens.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
                edges.insert(text.utf16.distance(from: text.startIndex, to: range.lowerBound))
                return true
            }
            var out: Set<Int> = []
            for (i, piece) in held.enumerated() {
                let lead = piece.text.prefix { $0.isWhitespace }.utf16.count
                if let first = piece.text.first(where: { !$0.isWhitespace }), !"ぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮー々んン".contains(first), edges.contains(at + lead) { out.insert(i) }
                at += piece.text.utf16.count
            }
            return out
        }

        private func startsLow(_ text: String) -> Bool { text.unicodeScalars.first.map { (0x3041...0x309F).contains($0.value) } ?? true }

        private func line(_ pieces: some Collection<Piece>) -> [Cue] {
            let real = pieces.filter { !$0.text.allSatisfy(\.isWhitespace) }
            guard let start = real.first?.start, let end = real.map(\.end).max() else { return [] }
            let text = HeardWords.tidy(SpeechText.joinCJK(Self.text(pieces).trimmingCharacters(in: .whitespacesAndNewlines)))
            guard text.contains(where: { $0.isLetter || $0.isNumber }), !SpeechText.isNoise(text, in: language) else { return [] }
            if HeardWords.skipsSounds && HeardWords.isOnlySound(text) { return [] }
            return [Cue(start: start, end: max(end, start + 600), text: text)]
        }

        private static func apart(_ cues: [Cue]) -> [Cue] {
            var out = cues
            for i in out.indices.dropLast() where out[i].end > out[i + 1].start { out[i] = Cue(start: out[i].start, end: max(out[i].start + 1, out[i + 1].start), text: out[i].text) }
            return out
        }
    }
}

/// Nhật ký ngắn của lượt nghe và dịch bằng iPhone: từng bước lúc nào xong, lỗi gì. Không ghi lời phim, tên phim, địa chỉ.
final class AppleTrace: @unchecked Sendable {
    static let shared = AppleTrace()

    private let lock = NSLock()
    private var began = Date()
    private var list: [String] = []
    private var once: Set<String> = []
    private var lines = 0, results = 0, translated = 0, calls = 0, slowest = 0.0

    func begin(_ text: String) {
        lock.withLock {
            began = Date()
            (list, once, lines, results, translated, calls, slowest) = ([], [], 0, 0, 0, 0, 0)
            list.append(text)
        }
    }

    func note(_ text: String, once key: String? = nil) {
        lock.withLock {
            if let key, !once.insert(key).inserted { return }
            if list.count < 40 { list.append(String(format: "%.1f giây: ", Date().timeIntervalSince(began)) + text) }
        }
    }

    func heard(_ count: Int) { lock.withLock { results += 1; lines += count } }

    func translated(_ count: Int, _ seconds: Double) {
        lock.withLock {
            translated += count
            calls += 1
            slowest = max(slowest, seconds)
        }
    }

    func text() -> String {
        lock.withLock {
            let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
            let system = ProcessInfo.processInfo.operatingSystemVersion
            var out = ["iPhone dịch sang tiếng Việt · Bản \(version) · iOS \(system.majorVersion).\(system.minorVersion)"] + list
            out.append(AppleSpeech.summary)
            out.append("nghe: \(results) đoạn, \(lines) dòng; dịch: \(translated) dòng trong \(calls) lần, lâu nhất \(String(format: "%.1f", slowest)) giây")
            return out.joined(separator: "\n")
        }
    }
}

#if compiler(>=6.2)
@available(iOS 26.0, *)
final class AppleEar: FilmEar, @unchecked Sendable {
    private let language: String
    private let told: @Sendable (String) -> Void
    private let report: @Sendable (Hearer.Event) -> Void
    private let lock = NSLock()
    private var session: Session?
    /// iOS chỉ cho vài lượt nghe cùng lúc: lượt cũ dừng hẳn rồi mới mở lượt mới.
    private var last: Task<Void, Never>?

    init(_ language: String, told: @escaping @Sendable (String) -> Void, report: @escaping @Sendable (Hearer.Event) -> Void) {
        (self.language, self.told, self.report) = (language, told, report)
    }

    var isWorking: Bool { lock.withLock { session }?.isBusy ?? false }

    func hear(_ sound: SoundReader, run id: Int, from: Int64) {
        pause()
        let new = Session(sound, language, id, from, told, report)
        lock.withLock {
            session = new
            let before = last
            last = Task.detached(priority: .userInitiated) {
                await before?.value
                await new.run()
            }
        }
    }

    func pause() {
        let old = lock.withLock { () -> Session? in
            defer { session = nil }
            return session
        }
        old?.stop()
    }

    func close() { pause() }

    /// Một lượt nghe từ một chỗ trong phim.
    private final class Session: @unchecked Sendable {
        private let sound: SoundReader
        private let language: String
        private let id: Int
        private let from: Int64
        private let told: @Sendable (String) -> Void
        private let report: @Sendable (Hearer.Event) -> Void

        private let lock = NSLock()
        private var stopped = false
        private var broken: Error?
        private var preparing = true
        /// Đang chờ iOS làm gì, từ lúc nào: có khi iOS im luôn, không trả lỗi, thì app phải tự bỏ cuộc.
        private var waitsFor = "mở bộ nghe"
        private var waitsSince = Date()
        private var fed: Int64
        /// Bộ nghe đã nghe tới đâu, và chắc chữ tới đâu.
        private var seen: Int64?
        private var sure: Int64?
        private var movedAt = Date()
        private var reported: Int64
        private var joiner: AppleSpeech.Joiner

        init(_ sound: SoundReader, _ language: String, _ id: Int, _ from: Int64, _ told: @escaping @Sendable (String) -> Void, _ report: @escaping @Sendable (Hearer.Event) -> Void) {
            (self.sound, self.language, self.id, self.from, self.told, self.report) = (sound, language, id, from, told, report)
            (fed, reported) = (from, from)
            joiner = AppleSpeech.Joiner(language: language)
        }

        /// Đang tải, đang mở, hoặc còn tiếng chưa nghe xong: im lặng lúc này không phải là hỏng.
        var isBusy: Bool { lock.withLock { !stopped && (preparing || fed - (sure ?? reported) > 5000) } }
        private var isStopped: Bool { lock.withLock { stopped } }
        private var isOff: Bool { lock.withLock { stopped || broken != nil } }

        private func wait(_ what: String) {
            lock.withLock {
                (preparing, waitsFor, waitsSince) = (true, what, Date())
            }
        }

        func stop() {
            lock.withLock { stopped = true }
            sound.stop()
        }

        func run() async {
            defer { sound.stop() }
            guard !isStopped else { return }
            wait("mở bộ nghe")
            let guardian = Task { [self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    let stuck = lock.withLock { !stopped && preparing && Date().timeIntervalSince(waitsSince) > 45 ? waitsFor : nil }
                    guard let stuck, !Task.isCancelled else { continue }
                    AppleTrace.shared.note("iOS im lặng quá lâu lúc " + stuck)
                    stop()
                    told("")
                    report(.failed("iPhone không trả lời lúc \(stuck). Anh kiểm tra mạng rồi thử lại, hoặc chọn bộ nghe khác."))
                    return
                }
            }
            defer { guardian.cancel() }
            do { try await listen() } catch {
                guard !isStopped else { return }
                AppleTrace.shared.note("lỗi bộ nghe: \((error as NSError).domain) \((error as NSError).code)")
                // Có máy đòi quyền nhận dạng giọng nói: xin một lần rồi nghe lại.
                if SFSpeechRecognizer.authorizationStatus() == .notDetermined, !(error is NasError) {
                    let answer = await withCheckedContinuation { done in SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0) } }
                    AppleTrace.shared.note("xin quyền nhận dạng giọng nói: " + (answer == .authorized ? "được" : "không được"))
                    if answer == .authorized, !isStopped { return report(.ended(run: id, at: lock.withLock { reported })) }
                }
                told("")
                report(.failed(errorText(error) ?? "bộ nghe của iPhone bị ngắt"))
            }
        }

        /// Bộ nghe mới của Apple nghe đúng hơn nhưng ít tiếng; tiếng nó không có thì dùng bộ đọc chính tả.
        private func open() async throws -> (any SpeechModule, Locale, @Sendable () async throws -> Void) {
            let names = AppleSpeech.locales(language).map { Locale(identifier: $0) }
            // iOS trả về tiếng gần giống khi không có đúng tiếng cần: phải so lại.
            func same(_ found: Locale?) -> Locale? { found.flatMap { AppleSpeech.code($0) == language ? $0 : nil } }
            if SpeechTranscriber.isAvailable {
                for name in names {
                    guard let locale = same(await SpeechTranscriber.supportedLocale(equivalentTo: name)) else { continue }
                    let ear = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange])
                    return (ear, locale, { [self] in for try await one in ear.results { take(one.text, one.range, isFinal: one.isFinal) } })
                }
            }
            for name in names {
                guard let locale = same(await DictationTranscriber.supportedLocale(equivalentTo: name)) else { continue }
                AppleTrace.shared.note("dùng bộ đọc chính tả", once: "chính tả")
                let ear = DictationTranscriber(locale: locale, preset: .timeIndexedLongDictation)
                return (ear, locale, { [self] in for try await one in ear.results { take(one.text, one.range, isFinal: one.isFinal) } })
            }
            throw NasError("Bộ nghe của iPhone này chưa có \(HeardFilm.name(of: language)).")
        }

        private func listen() async throws {
            let trace = AppleTrace.shared
            let (ear, locale, read) = try await open()
            // iOS chỉ cho app giữ một số tiếng: đầy thì trả bớt tiếng cũ, không thì tiếng mới không tải được.
            let kept = await AssetInventory.reservedLocales
            if kept.count >= AssetInventory.maximumReservedLocales, !kept.contains(where: { $0.identifier(.bcp47) == locale.identifier(.bcp47) }), let old = kept.first {
                _ = await AssetInventory.release(reservedLocale: old)
            }
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [ear]) {
                trace.note("tải bộ nghe \(locale.identifier)")
                let progress = request.progress
                wait("tải bộ nghe \(HeardFilm.name(of: language))")
                let watch = Task { [self] in
                    var last = -1.0
                    while !Task.isCancelled {
                        if progress.fractionCompleted != last {
                            last = progress.fractionCompleted
                            wait("tải bộ nghe \(HeardFilm.name(of: language))")
                        }
                        told("đang tải bộ nghe của iPhone \(Int(progress.fractionCompleted * 100))%")
                        try? await Task.sleep(for: .milliseconds(500))
                    }
                }
                defer { watch.cancel() }
                try await request.downloadAndInstall()
                watch.cancel()
                trace.note("tải xong bộ nghe")
            }
            wait("mở bộ nghe")
            told("")
            guard !isStopped else { return }
            guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [ear]) else { throw NasError("Bộ nghe của iPhone không nhận kiểu tiếng nào.") }
            trace.note("bộ nghe \(locale.identifier), \(Int(format.sampleRate)) Hz", once: "mở")
            let analyzer = SpeechAnalyzer(modules: [ear], options: SpeechAnalyzer.Options(priority: .userInitiated, modelRetention: .processLifetime))
            let (stream, feed) = AsyncStream.makeStream(of: AnalyzerInput.self)
            let reading = Task {
                do { try await read() } catch {
                    lock.withLock { if broken == nil { broken = error } }
                }
            }
            let progress = Task {
                while !Task.isCancelled {
                    let range = await analyzer.volatileRange
                    move(range)
                    try? await Task.sleep(for: .milliseconds(400))
                }
            }
            defer {
                progress.cancel()
                feed.finish()
            }
            do {
                try await analyzer.start(inputSequence: stream)
                lock.withLock { preparing = false }
                let end = await pump(format, feed)
                if isOff {
                    await analyzer.cancelAndFinishNow()
                    reading.cancel()
                    if let error = lock.withLock({ broken }) { throw error }
                    return
                }
                feed.finish()
                wait("nghe nốt đoạn cuối")
                try await analyzer.finalizeAndFinishThroughEndOfInput()
                _ = await reading.value
                if let error = lock.withLock({ broken }) { throw error }
                guard !isStopped else { return }
                let (start, lines) = lock.withLock { () -> (Int64, [Cue]) in
                    defer { reported = max(reported, end) }
                    return (reported, joiner.flush())
                }
                send(lines, from: start, to: max(start, end))
                report(.ended(run: id, at: end))
            } catch {
                await analyzer.cancelAndFinishNow()
                reading.cancel()
                throw error
            }
        }

        // MARK: - Đưa tiếng vào

        private func pump(_ format: AVAudioFormat, _ feed: AsyncStream<AnalyzerInput>.Continuation) async -> Int64 {
            await withCheckedContinuation { done in
                let thread = Thread { [self] in done.resume(returning: send(format, feed)) }
                thread.name = "iphone-nghe"
                thread.qualityOfService = .userInitiated
                thread.start()
            }
        }

        private func send(_ format: AVAudioFormat, _ feed: AsyncStream<AnalyzerInput>.Continuation) -> Int64 {
            guard let raw = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true) else { return from }
            let converter = raw == format ? nil : AVAudioConverter(from: raw, to: format)
            var buffer = [Int16](repeating: 0, count: 3200)
            // Giờ của từng khúc phải nối nhau khít: đếm theo mẫu tiếng, chỉ đặt lại khi phim nhảy thật.
            var next: Int64?, base = CMTime.zero, sent: Int64 = 0
            while !isOff {
                let (count, at) = sound.read(&buffer)
                if count == 0 {
                    if sound.isOver { break }
                    tell()
                    continue
                }
                if at + Int64(count) / 16 < from { continue }
                AppleTrace.shared.note("có tiếng phim", once: "tiếng")
                let place = at * 16
                if let now = next, place < now - 3200 { continue }
                if next.map({ place > $0 + 3200 }) ?? true {
                    next = place
                    base = CMTime(value: place, timescale: 16_000)
                    sent = 0
                }
                guard let piece = pcm(buffer, count, raw), let out = converter.map({ convert(piece, $0, format) }) ?? piece, out.frameLength > 0 else {
                    next = (next ?? place) + Int64(count)
                    continue
                }
                let time = base + CMTime(value: sent, timescale: CMTimeScale(format.sampleRate))
                sent += Int64(out.frameLength)
                next = (next ?? place) + Int64(count)
                feed.yield(AnalyzerInput(buffer: out, bufferStartTime: time))
                lock.withLock { fed = max(fed, at + Int64(count) / 16) }
                tell()
                // Bộ nghe chậm hơn mạng thì chờ nó, đừng dồn cả phim vào RAM. Nó không báo tiến độ thì thôi, khỏi chờ.
                while !isOff, lock.withLock({ seen.map { fed - $0 > 60_000 } ?? false && Date().timeIntervalSince(movedAt) < 10 }) {
                    Thread.sleep(forTimeInterval: 0.1)
                    tell()
                }
            }
            return lock.withLock { fed }
        }

        private func pcm(_ samples: [Int16], _ count: Int, _ format: AVAudioFormat) -> AVAudioPCMBuffer? {
            guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)), let data = out.int16ChannelData else { return nil }
            out.frameLength = AVAudioFrameCount(count)
            samples.withUnsafeBufferPointer { if let first = $0.baseAddress { data[0].update(from: first, count: count) } }
            return out
        }

        private func convert(_ piece: AVAudioPCMBuffer, _ converter: AVAudioConverter, _ format: AVAudioFormat) -> AVAudioPCMBuffer? {
            let room = AVAudioFrameCount(Double(piece.frameLength) * format.sampleRate / 16_000) + 512
            guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: room) else { return nil }
            var given = false, error: NSError?
            converter.convert(to: out, error: &error) { _, status in
                if given {
                    status.pointee = .noDataNow
                    return nil
                }
                given = true
                status.pointee = .haveData
                return piece
            }
            return error == nil ? out : nil
        }

        // MARK: - Nhận chữ

        private static func ms(_ time: CMTime) -> Int64? { time.isNumeric ? Int64((time.seconds * 1000).rounded()) : nil }

        private func move(_ range: CMTimeRange?) {
            guard let range else { return }
            lock.withLock {
                if let end = Self.ms(range.end), end > seen ?? -1 {
                    seen = end
                    movedAt = Date()
                    waitsSince = Date()
                }
                if let start = Self.ms(range.start), start > sure ?? -1 { sure = start }
            }
        }

        private func take(_ text: AttributedString, _ range: CMTimeRange, isFinal: Bool) {
            guard isFinal, !isStopped else { return }
            let from = Self.ms(range.start) ?? lock.withLock { reported }, to = Self.ms(range.end) ?? from + 2000
            var pieces: [AppleSpeech.Piece] = []
            for run in text.runs {
                let word = String(text[run.range].characters), span = run.audioTimeRange
                let start = span.flatMap { Self.ms($0.start) } ?? pieces.last?.end ?? from
                pieces.append(.init(text: word, start: start, end: max(start, span.flatMap { Self.ms($0.end) } ?? (pieces.isEmpty ? to : start))))
            }
            let (start, end, lines) = lock.withLock { () -> (Int64, Int64, [Cue]) in
                let old = min(reported, max(self.from, from))
                let lines = joiner.add(pieces)
                // Câu còn dở thì coi như chưa nghe tới đó, lỡ dừng giữa chừng thì lần sau nghe lại từ đầu câu.
                let edge = min(to, joiner.held.first?.start ?? to)
                reported = max(reported, edge)
                return (old, max(old, edge), lines)
            }
            send(lines, from: start, to: end)
        }

        private func send(_ lines: [Cue], from: Int64, to: Int64) {
            let lines = lines.filter { $0.end > self.from }
            if !lines.isEmpty { AppleTrace.shared.note("câu đầu tiên, ở giây \(lines[0].start / 1000) của phim", once: "câu") }
            AppleTrace.shared.heard(lines.count)
            report(.heard(run: id, lines, from: from, to: to))
        }

        /// Đoạn không ai nói thì không có chữ, nhưng vẫn là đã nghe.
        private func tell() {
            let part = lock.withLock { () -> (Int64, Int64, [Cue])? in
                var edge = min(fed, sure ?? fed - 20_000) - 1000, lines: [Cue] = []
                if let first = joiner.held.first, let last = joiner.held.last {
                    // Đã nghe qua câu dở hơn một giây rưỡi mà không có chữ nào nối vào: câu đó xong rồi.
                    if edge > last.end + 1500 { lines = joiner.flush() } else { edge = min(edge, first.start) }
                }
                guard !lines.isEmpty || edge > reported + 2000 else { return nil }
                defer { reported = max(reported, edge) }
                return (reported, max(reported, edge), lines)
            }
            if let part { if part.2.isEmpty { report(.heard(run: id, [], from: part.0, to: part.1)) } else { send(part.2, from: part.0, to: part.1) } }
        }
    }
}
#endif
