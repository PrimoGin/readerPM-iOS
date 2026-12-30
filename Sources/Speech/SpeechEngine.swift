import Foundation
import Libs
import os

/// Các mô hình đang mở: dò tiếng nói, nghe ra chữ, lọc nhạc nền. Chỉ dùng trên luồng của `Hearer`.
private final class SpeechEngine {
    static let rate = 16_000

    struct Segment {
        /// Mẫu đầu tiên, tính từ lúc `reset`.
        let start: Int64
        let samples: [Float]
    }

    private var vad: OpaquePointer
    /// Bộ dò đang cắt câu ngắn cho phim Nhật.
    private(set) var cutsShort = false
    /// Mẫu đã đưa vào từ lúc `reset`, và trong đó bao nhiêu mẫu là của bộ dò cũ.
    private var fed: Int64 = 0
    private var shift: Int64 = 0
    private var recognizer: OpaquePointer?
    private let denoiser: OpaquePointer?
    private let model: SpeechModel
    private var language = "auto"
    private let names: String
    private var tiny: TinyRecognizer?
    private var guesser: TinyLanguage?

    init(_ model: SpeechModel, language: String, denoises: Bool, names: String) throws {
        self.model = model
        self.names = names
        hearsLong = model.isTiny || model == .nano || (model == .haas && (model.active?.n ?? 1) >= 2)
        let short = !hearsLong && Self.isJapanese(model, language)
        guard let made = Self.detector(model, short: short) else { throw NasError("không mở được bộ dò tiếng nói") }
        vad = made
        cutsShort = short

        let words = Words()
        var cleaner: OpaquePointer?
        if denoises && SpeechModel.denoise.isReady {
            var d = SherpaOnnxOfflineSpeechDenoiserConfig()
            d.model.dpdfnet.model = words[SpeechModel.denoise.path("dpdfnet2.onnx")]
            d.model.num_threads = 1
            d.model.provider = words["cpu"]
            cleaner = SherpaOnnxCreateOfflineSpeechDenoiser(&d) // không mở được thì nghe thẳng
        }
        denoiser = cleaner
        try open(language)
    }

    static func isJapanese(_ model: SpeechModel, _ language: String) -> Bool { model == .haas || model == .moonshine || language == "ja" }

    /// Phim Nhật cắt câu ngắn, trừ mấy bộ nghe đúng hơn khi có nhiều chữ xung quanh. Android đo 30/12 bằng đúng bộ dò này, tỉ lệ
    /// chữ sai khi đổi 4 giây thành 15: TinyASR 9,1 xuống 6,1%, Nano 8,7 xuống 7,2%, Haas-ja 1.5 không đổi mà hội thoại đúng hơn;
    /// Haas-ja 1.0 thì ngược lại, 5,3 lên 8,2%. App luôn nghe trước chỗ đang xem nên câu dài không làm chữ hiện trễ.
    private let hearsLong: Bool
    func wantsShort(_ language: String) -> Bool { !hearsLong && Self.isJapanese(model, language) }

    /// `short`: câu tối đa 4 giây thay cho 15. Quá mức thì bộ dò nhận cả chỗ nghỉ ngắn, không cắt giữa chữ. Android đo trên
    /// giọng đọc Nhật: câu dài nhất từ 12,1 xuống 6,8 giây mà nghe không sai thêm; 3 giây thì sai nhiều hơn.
    private static func detector(_ model: SpeechModel, short: Bool) -> OpaquePointer? {
        let words = Words()
        // Phim: lời nói lẫn nhạc nhỏ hơn với bộ dò, và câu ngắn "Yes." vẫn là một câu.
        var v = SherpaOnnxVadModelConfig()
        v.silero_vad.model = words[model.path("silero_vad.onnx")]
        v.silero_vad.threshold = 0.4
        v.silero_vad.min_silence_duration = 0.5
        v.silero_vad.min_speech_duration = 0.2
        v.silero_vad.window_size = 512
        v.silero_vad.max_speech_duration = short ? 4 : 15
        v.sample_rate = Int32(Self.rate)
        v.num_threads = 1
        v.provider = words["cpu"]
        return SherpaOnnxCreateVoiceActivityDetector(&v, 60)
    }

    /// Vừa biết phim nói tiếng Nhật: đổi bộ dò. Chỉ gọi lúc không ai đang nói và đã lấy hết câu, để khỏi mất chữ.
    func cutShort() {
        guard !cutsShort else { return }
        cutsShort = true
        guard let made = Self.detector(model, short: true) else { return }
        SherpaOnnxDestroyVoiceActivityDetector(vad)
        vad = made
        shift = fed
    }

    deinit {
        SherpaOnnxDestroyVoiceActivityDetector(vad)
        if let recognizer { SherpaOnnxDestroyOfflineRecognizer(recognizer) }
        if let denoiser { SherpaOnnxDestroyOfflineSpeechDenoiser(denoiser) }
    }

    /// Mở bộ nghe; SenseVoice giữ ở một tiếng, hoặc "auto" là tự đoán từng câu.
    func open(_ language: String) throws {
        if let recognizer { SherpaOnnxDestroyOfflineRecognizer(recognizer) }
        recognizer = nil
        self.language = language
        if model.isTiny {
            (tiny, guesser) = (nil, nil)
            guard language != "auto" else { return guesser = try TinyLanguage(model) }
            guard let pack = SpeechModel.tiny(for: language), pack.isReady else { throw NasError(SpeechModel.tinyMissing(language)) }
            tiny = try TinyRecognizer(pack, language: language, names: names)
            return
        }
        let words = Words()
        var c = SherpaOnnxOfflineRecognizerConfig()
        c.feat_config.sample_rate = Int32(Self.rate)
        c.feat_config.feature_dim = 80
        let m = model
        switch m {
        case .vietnamese, .haas:
            let small = m.path("encoder.int4.onnx")
            c.model_config.transducer.encoder = words[m == .haas && FileManager.default.fileExists(atPath: small) ? small : m.path("encoder.int8.onnx")]
            c.model_config.transducer.decoder = words[m.path(m == .haas ? "decoder.int8.onnx" : "decoder.onnx")]
            c.model_config.transducer.joiner = words[m.path("joiner.int8.onnx")]
            if m == .haas { c.model_config.model_type = words["nemo_transducer"] }
        case .moonshine:
            c.model_config.moonshine.encoder = words[m.path("encoder_model.ort")]
            c.model_config.moonshine.merged_decoder = words[m.path("decoder_model_merged.ort")]
        case .nano:
            c.model_config.cohere_transcribe.encoder = words[m.path("encoder.int8.onnx")]
            c.model_config.cohere_transcribe.decoder = words[m.path("decoder.int8.onnx")]
            c.model_config.cohere_transcribe.language = words["en"] // tiếng thật đặt theo từng câu
            c.model_config.cohere_transcribe.use_punct = 1
            c.model_config.cohere_transcribe.use_itn = 1
        default:
            c.model_config.sense_voice.model = words[m.path("model.int8.onnx")]
            c.model_config.sense_voice.language = words[language]
            c.model_config.sense_voice.use_itn = 1
        }
        c.model_config.tokens = words[m.path("tokens.txt")]
        c.model_config.num_threads = 2 // hai nhân nhanh của iPhone; nhiều hơn chỉ nóng máy
        c.model_config.provider = words["cpu"]
        c.decoding_method = words["greedy_search"]
        guard let made = SherpaOnnxCreateOfflineRecognizer(&c) else { throw NasError("không mở được mô hình nghe") }
        recognizer = made
    }

    // MARK: - Dò tiếng nói

    var isSpeaking: Bool { SherpaOnnxVoiceActivityDetectorDetected(vad) != 0 }

    func feed(_ window: [Float]) {
        fed += Int64(window.count)
        SherpaOnnxVoiceActivityDetectorAcceptWaveform(vad, window, Int32(window.count))
    }
    func flush() { SherpaOnnxVoiceActivityDetectorFlush(vad) }
    func reset() {
        SherpaOnnxVoiceActivityDetectorClear(vad)
        SherpaOnnxVoiceActivityDetectorReset(vad)
        fed = 0
        shift = 0
    }

    func next() -> Segment? {
        guard SherpaOnnxVoiceActivityDetectorEmpty(vad) == 0, let raw = SherpaOnnxVoiceActivityDetectorFront(vad) else { return nil }
        defer {
            SherpaOnnxDestroySpeechSegment(raw)
            SherpaOnnxVoiceActivityDetectorPop(vad)
        }
        let count = Int(raw.pointee.n)
        guard count > 0, let samples = raw.pointee.samples else { return Segment(start: shift + Int64(raw.pointee.start), samples: []) }
        return Segment(start: shift + Int64(raw.pointee.start), samples: Array(UnsafeBufferPointer(start: samples, count: count)))
    }

    // MARK: - Nghe

    /// Câu này nói tiếng gì; chỉ có ở TinyASR lúc chưa biết tiếng phim.
    func identify(_ samples: [Float]) -> (language: String, sure: Double) { guesser?.identify(clean(samples)) ?? ("", 0) }

    /// TinyASR nghe hội thoại tiếng Nhật: nghe cả câu và từng mẩu, trả về các dòng khi mẩu nhiều chữ hơn hẳn.
    func talk(_ samples: [Float]) -> (whole: String, lines: [TalkCut.Part]) {
        guard let tiny else { return ("", []) }
        let sound = clean(samples), whole = tiny.hear(sound), at = TalkCut.cuts(sound)
        guard at.count > 2 else { return (whole, []) }
        let parts = zip(at, at.dropFirst()).map { TalkCut.Part(from: $0, to: $1, text: tiny.hear(Array(sound[$0..<$1]))) }
        return (whole, TalkCut.isBetter(parts, than: whole) ? TalkCut.lines(parts) : [])
    }

    func hear(_ samples: [Float]) -> (text: String, language: String) {
        if model.isTiny { return (tiny?.hear(clean(samples)) ?? "", language) }
        let sound = model == .haas ? Self.louder(clean(samples)) : clean(samples)
        let first = once(sound)
        // Thư viện bản 2.0.4 cho Nano tối đa 6 mã mỗi giây, nói nhanh thì cụt câu: nối im lặng vào sau rồi nghe lại.
        guard model == .nano, first.count > 0, first.count >= sound.count * 6 / Self.rate - 1 else { return (first.text, first.language) }
        let again = once(sound + [Float](repeating: 0, count: sound.count + 3 * Self.rate))
        return again.text.count > first.text.count ? (again.text, again.language) : (first.text, first.language)
    }

    private func once(_ sound: [Float]) -> (text: String, language: String, count: Int) {
        guard let recognizer, let stream = SherpaOnnxCreateOfflineStream(recognizer) else { return ("", "", 0) }
        defer { SherpaOnnxDestroyOfflineStream(stream) }
        if model == .nano {
            // Trong bản đã bọc, `use_itn` bằng 0 nghĩa là tự nhận tiếng.
            let isKnown = language != "auto"
            SherpaOnnxOfflineStreamSetOption(stream, "language", isKnown ? language : "en")
            SherpaOnnxOfflineStreamSetOption(stream, "use_itn", isKnown ? "1" : "0")
        }
        SherpaOnnxAcceptWaveformOffline(stream, Int32(Self.rate), sound, Int32(sound.count))
        SherpaOnnxDecodeOfflineStream(recognizer, stream)
        guard let result = SherpaOnnxGetOfflineStreamResult(stream) else { return ("", "", 0) }
        defer { SherpaOnnxDestroyOfflineRecognizerResult(result) }
        let text = result.pointee.text.map { String(cString: $0) } ?? ""
        let spoken = result.pointee.lang.map { String(cString: $0) } ?? "" // "<|ja|>"
        return (text, spoken.filter(\.isLetter), Int(result.pointee.count))
    }

    /// Haas-ja nghe kém khi tiếng quá nhỏ.
    private static func louder(_ samples: [Float]) -> [Float] {
        let peak = samples.reduce(0) { max($0, abs($1)) }
        guard peak >= 1e-4, peak < 0.25 else { return samples }
        let gain = min(8, 0.5 / peak)
        return samples.map { $0 * gain }
    }

    private func clean(_ samples: [Float]) -> [Float] {
        guard let denoiser, let out = SherpaOnnxOfflineSpeechDenoiserRun(denoiser, samples, Int32(samples.count), Int32(Self.rate)) else { return samples }
        defer { SherpaOnnxDestroyDenoisedAudio(out) }
        let n = Int(out.pointee.n)
        guard n > 0, Int(out.pointee.sample_rate) == Self.rate, let first = out.pointee.samples else { return samples }
        return Array(UnsafeBufferPointer(start: first, count: n))
    }

    /// Giữ các chuỗi C sống tới khi thư viện đọc xong cấu hình.
    private final class Words {
        private var kept: [UnsafeMutablePointer<CChar>] = []
        subscript(_ text: String) -> UnsafePointer<CChar>? {
            guard let copy = strdup(text) else { return nil }
            kept.append(copy)
            return UnsafePointer(copy)
        }
        deinit { kept.forEach { free($0) } }
    }
}

/// Luồng nghe: lấy tiếng từ `PCMTap`, cắt câu, ra chữ. Mô hình mở một lần, dùng cho mọi lượt đọc của phim.
final class Hearer: @unchecked Sendable {
    enum Event: Sendable {
        /// Các câu mới (mili giây trong phim) và đoạn đã nghe xong.
        case heard(run: Int, [Cue], from: Int64, to: Int64)
        /// Đã chắc phim nói tiếng gì.
        case language(String)
        /// Nghe lại một câu bằng đúng tiếng của phim: thay mọi câu cũ trong khoảng này.
        case redone([Cue], from: Int64, to: Int64)
        /// Câu đang nghe dở, thay cho mọi câu dở trước đó. Hiện ngay nhưng chưa cất.
        case draft(run: Int, [Cue])
        /// Lượt đọc này hết tiếng; `at` là chỗ dừng.
        case ended(run: Int, at: Int64)
        case failed(String)
    }

    private struct Run {
        let id: Int
        let sound: SoundReader
        /// Bỏ qua tiếng trước mốc này (khi phải đọc từ đầu phim).
        let from: Int64
    }

    private let model: SpeechModel
    private var isVietnamese: Bool { model == .vietnamese }
    private let denoises: Bool
    private let names: String
    private let report: @Sendable (Event) -> Void

    private let lock = NSCondition()
    private var waiting: Run?
    private var current = 0
    private var closed = false
    private var working = false

    /// Đang mở mô hình hoặc đang nghe một câu, không phải đang chờ tiếng phim.
    var isWorking: Bool {
        lock.lock()
        defer { lock.unlock() }
        return working
    }

    private func setWorking(_ on: Bool) {
        lock.lock()
        working = on
        lock.unlock()
    }

    // Chỉ luồng nghe đụng tới.
    private var language: String
    private var votes: [String: Int] = [:]
    private var voted = 0
    private var told = ""
    /// Tiếng của các câu nghe lúc chưa biết phim nói tiếng gì, giữ lại để nghe lại cho đúng.
    private struct Early {
        let from: Int64
        let to: Int64
        let sound: [Float]
        let spoken: String
    }
    private var early: [Early] = []
    private var earlySize = 0
    /// TinyASR chưa biết tiếng phim: các câu nằm chờ, biết rồi thì nghe bù nên không mất câu nào.
    private var held: [Early] = []
    private var tally = FilmTally()
    private var isDead = false

    /// Đổi bộ nghe giữa phim: bộ cũ đóng hẳn rồi mới mở bộ mới, để RAM không phải chứa cả hai.
    private static let room = DispatchSemaphore(value: 1)

    init(_ model: SpeechModel, language: String, denoises: Bool, names: String = "", report: @escaping @Sendable (Event) -> Void) {
        self.model = model
        self.language = language.isEmpty ? "auto" : language
        self.denoises = denoises
        self.names = names
        self.report = report
        let thread = Thread { [weak self] in self?.loop() }
        thread.name = "nghe-phim"
        thread.stackSize = 8 << 20
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    /// Bắt đầu nghe từ một nguồn mới; nguồn cũ bị bỏ.
    func hear(_ sound: SoundReader, run id: Int, from: Int64) {
        lock.lock()
        waiting?.sound.stop()
        waiting = Run(id: id, sound: sound, from: from)
        current = id
        lock.signal()
        lock.unlock()
    }

    func pause() {
        lock.lock()
        waiting?.sound.stop()
        waiting = nil
        current = -1
        lock.unlock()
    }

    func close() {
        lock.lock()
        closed = true
        waiting?.sound.stop()
        waiting = nil
        current = -1
        lock.broadcast()
        lock.unlock()
    }

    private func isCurrent(_ id: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return !closed && current == id
    }

    private func loop() {
        var engine: SpeechEngine?
        var hasRoom = false
        defer {
            engine = nil
            if hasRoom { Self.room.signal() }
        }
        while true {
            lock.lock()
            while !closed && waiting == nil { lock.wait() }
            let run = waiting
            waiting = nil
            let stop = closed
            lock.unlock()
            guard !stop, let run else { return }
            setWorking(true)
            defer { setWorking(false) }
            do {
                if engine == nil {
                    hasRoom = Self.room.wait(timeout: .now() + 15) == .success
                    // Giả lập trả về 0: không biết thì cứ mở.
                    let free = Int(os_proc_available_memory())
                    if free > 0, free < model.memory { throw NasError("iPhone đang thiếu RAM cho \(model.name). Anh chọn SenseVoice, hoặc đóng app rồi mở lại.") }
                    engine = try SpeechEngine(model, language: language, denoises: denoises, names: names)
                }
                if let engine { listen(run, engine) }
            } catch {
                run.sound.stop()
                report(.failed(errorText(error) ?? "không mở được mô hình nghe"))
                return
            }
        }
    }

    // MARK: - Một lượt đọc

    private static let window = 512
    /// Tiếng giữ thêm trước và sau mỗi câu, để không mất âm đầu và âm cuối.
    private static let pad = Int64(SpeechEngine.rate / 5)
    private static let keep = SpeechEngine.rate * 40

    private func listen(_ run: Run, _ engine: SpeechEngine) {
        defer { run.sound.stop() }
        engine.reset()
        held = []
        var ring = [Float](repeating: 0, count: Self.keep)
        var buffer = [Int16](repeating: 0, count: 3200)
        var window: [Float] = []
        window.reserveCapacity(Self.window)
        var fed: Int64 = 0          // mẫu đã đưa vào bộ dò từ mốc `base`
        var base: Int64 = -1        // mili giây trong phim của mẫu số 0
        var expected: Int64 = -1
        var speechFrom: Int64?      // câu đang nói dở bắt đầu ở đâu
        var reported: Int64 = -1
        var cues: [Cue] = []
        var toldAt = Date()

        func time(_ sample: Int64) -> Int64 { base + sample * 1000 / Int64(SpeechEngine.rate) }

        func collect() {
            while let segment = engine.next() {
                let n = Int64(segment.samples.count)
                guard n >= Int64(SpeechEngine.rate / 5) else { continue }
                let from = max(0, segment.start - Self.pad), to = min(fed, segment.start + n + Self.pad)
                var sound = segment.samples
                if from >= fed - Int64(Self.keep), to - from > n, to - from <= Int64(Self.keep) {
                    sound = (from..<to).map { ring[Int($0 % Int64(Self.keep))] }
                }
                let start = time(segment.start), end = start + n * 1000 / Int64(SpeechEngine.rate)
                if model.isTiny, language == "auto" {
                    held.append(Early(from: start, to: end, sound: sound, spoken: ""))
                    // Câu ngắn dễ nhận nhầm, chỉ dùng khi phim toàn câu ngắn.
                    if n >= Int64(SpeechEngine.rate * 3 / 2) || held.count > 8 {
                        let (spoken, sure) = engine.identify(sound)
                        tally.line(spoken, sure)
                    }
                    settle(held.count >= 30)
                    if isDead { return }
                    continue
                }
                if model.isTiny {
                    cues += tinyWords(engine, sound, from: start, to: end)
                    continue
                }
                let (text, spoken) = engine.hear(sound)
                cues += words(text, from: start, to: end)
                guard model == .senseVoice, language == "auto" else { continue }
                if earlySize < SpeechEngine.rate * 240 {
                    early.append(Early(from: start, to: end, sound: sound, spoken: spoken))
                    earlySize += sound.count
                }
                guard vote(spoken, n, text, engine) else { continue }
                // Báo các câu còn cầm trong tay trước, rồi mới thay những câu nghe nhầm tiếng.
                report(.heard(run: run.id, cues, from: reported, to: reported))
                cues = []
                for one in early where one.spoken != language {
                    report(.redone(words(engine.hear(one.sound).text, from: one.from, to: one.to), from: one.from, to: one.to))
                }
                early = []
            }
        }
        /// Biết tiếng phim rồi thì mở đúng gói và nghe bù các câu đang chờ.
        func settle(_ now: Bool) {
            guard !held.isEmpty, language == "auto" else { return }
            let code = tally.known(now)
            guard !code.isEmpty else {
                // Toàn nhạc và tiếng động, không có lời nào.
                if now || tally.isFull { (held, tally) = ([], FilmTally()) }
                return
            }
            language = code
            report(.language(code))
            do { try engine.open(code) } catch {
                isDead = true
                report(.failed(errorText(error) ?? "không mở được TinyASR"))
                return
            }
            while let one = held.first, isCurrent(run.id) {
                cues += tinyWords(engine, one.sound, from: one.from, to: one.to)
                held.removeFirst()
            }
        }
        /// Báo phần đã chắc: không tính câu còn đang nói dở, và câu còn chờ biết tiếng phim.
        func tell(_ sure: Int64) {
            let to = min(sure, held.first?.from ?? sure)
            guard !isDead, reported >= 0, to > reported || !cues.isEmpty || (!held.isEmpty && Date().timeIntervalSince(toldAt) > 1) else { return }
            toldAt = Date()
            report(.heard(run: run.id, cues, from: reported, to: max(reported, to)))
            cues = []
            reported = max(reported, to)
        }

        while isCurrent(run.id), !isDead {
            setWorking(false)
            let (count, at) = run.sound.read(&buffer)
            setWorking(true)
            if count == 0 {
                guard run.sound.isOver else { continue }
                // Bị dừng giữa chừng: bỏ câu đang nói dở, lượt sau nghe lại trọn câu.
                guard isCurrent(run.id) else { return }
                if base >= 0 {
                    engine.flush()
                    collect()
                    settle(true)
                    tell(time(fed))
                }
                if isCurrent(run.id), !isDead { report(.ended(run: run.id, at: base < 0 ? run.from : time(fed))) }
                return
            }
            if at + Int64(count) * 1000 / Int64(SpeechEngine.rate) < run.from { continue }
            if base >= 0 && abs(at - expected) > 400 {
                // Tiếng bị hở một quãng: chốt phần trước, đếm lại từ đây.
                engine.flush()
                collect()
                tell(at)
                engine.reset()
                base = -1
            }
            if base < 0 {
                base = at
                fed = 0
                window.removeAll(keepingCapacity: true)
                speechFrom = nil
                reported = at
            }
            expected = at + Int64(count) * 1000 / Int64(SpeechEngine.rate)
            for i in 0..<count {
                window.append(Float(buffer[i]) / 32768)
                guard window.count == Self.window else { continue }
                for value in window {
                    ring[Int(fed % Int64(Self.keep))] = value
                    fed += 1
                }
                engine.feed(window)
                window.removeAll(keepingCapacity: true)
                if engine.isSpeaking {
                    if speechFrom == nil { speechFrom = max(reported, time(fed) - 700) }
                } else {
                    speechFrom = nil
                }
                collect()
                if !engine.cutsShort, !engine.isSpeaking, engine.wantsShort(language) { engine.cutShort() }
            }
            let sure = speechFrom ?? time(fed) - 700
            if !cues.isEmpty || sure - reported > 3000 { tell(sure) }
        }
    }

    // MARK: - Phim nói tiếng gì

    /// Đoán từng câu thì câu ngắn hay bị nhầm tiếng. Các câu dài đầu tiên phần lớn cùng một tiếng thì giữ bộ nghe ở
    /// tiếng đó cho cả phim. Trả về true khi vừa chốt.
    /// Tiếng Anh thì không chốt: nhạc nền và tiếng động hay bị đoán thành "The.", chốt nhầm là hỏng cả phim,
    /// mà để tự đoán thì phim Anh vẫn nghe đúng.
    private func vote(_ spoken: String, _ samples: Int64, _ text: String, _ engine: SpeechEngine) -> Bool {
        guard samples >= Int64(SpeechEngine.rate), SpeechText.isSure(text, of: spoken) else { return false }
        votes[spoken, default: 0] += 1
        voted += 1
        if voted >= 40 {
            votes = votes.mapValues { $0 / 2 }
            voted = votes.values.reduce(0, +)
        }
        guard let top = votes.max(by: { $0.value < $1.value }), top.value * 4 >= voted * 3 else { return false }
        if top.key == "en" {
            if voted >= 8, told != "en" {
                told = "en"
                report(.language("en"))
            }
            return false
        }
        // Có chữ kana thì chắc chắn là tiếng Nhật, khỏi chờ lâu.
        guard voted >= (top.key == "ja" ? 6 : 12) else { return false }
        do {
            try engine.open(top.key)
            language = top.key
            report(.language(top.key))
            return true
        } catch {
            // Mở lại không được: mở kiểu tự đoán như cũ, lát nữa thử lại.
            votes = [:]
            voted = 0
            try? engine.open("auto")
            return false
        }
    }

    private func tinyWords(_ engine: SpeechEngine, _ sound: [Float], from: Int64, to: Int64) -> [Cue] {
        guard language == "ja" else { return words(engine.hear(sound).text, from: from, to: to) }
        let (whole, lines) = engine.talk(sound), rate = Int64(SpeechEngine.rate)
        guard !lines.isEmpty else { return words(whole, from: from, to: to) }
        // `sound` có thêm một chút tiếng ở trước câu.
        let zero = from - min(Self.pad, max(0, Int64(sound.count) - (to - from) * rate / 1000)) * 1000 / rate
        return lines.flatMap { one -> [Cue] in
            let start = max(from, zero + Int64(one.from) * 1000 / rate), end = min(to, zero + Int64(one.to) * 1000 / rate)
            return end > start ? words(one.text, from: start, to: end) : []
        }
    }

    private func words(_ text: String, from: Int64, to: Int64) -> [Cue] {
        if SpeechText.isNoise(text, in: language) { return [] }
        if SpeechEngine.isJapanese(model, language) && HeardWords.skipsSounds && HeardWords.isOnlySound(text) { return [] }
        let text = HeardWords.tidy(text)
        return SpeechText.cues(isVietnamese ? SpeechText.sentenceCase(text) : text, from: from, to: to)
    }
}

/// Chỉnh chữ máy nghe ra cho giống phụ đề.
enum SpeechText {
    /// Chia câu dài ở chỗ ngắt, mỗi phần được chia giờ theo độ dài chữ.
    static func cues(_ raw: String, from: Int64, to: Int64) -> [Cue] {
        let text = joinCJK(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        guard text.contains(where: { $0.isLetter || $0.isNumber }) else { return [] }
        let parts = split(text)
        let total = max(1, parts.reduce(0) { $0 + $1.count })
        var out: [Cue] = []
        var at = from
        for (i, part) in parts.enumerated() {
            let end = i == parts.count - 1 ? to : at + (to - from) * Int64(part.count) / Int64(total)
            out.append(Cue(start: at, end: end, text: part))
            at = end
        }
        return out
    }

    /// Chữ mô hình bịa ra từ nhạc nền hay tiếng động.
    static func isNoise(_ text: String, in language: String) -> Bool {
        let letters = text.filter { $0.isLetter || $0.isNumber }
        if ["the", "i"].contains(letters.lowercased()) { return true }
        guard ["ja", "zh", "ko", "yue"].contains(language) else { return false }
        if language == "ja" && letters.count <= 1 { return true }
        return !letters.contains { isCJK($0) || isHangul($0) || $0.isNumber } && text.split(whereSeparator: \.isWhitespace).count <= 2
    }

    /// Câu này đủ rõ để tính là phim nói tiếng đó.
    static func isSure(_ text: String, of language: String) -> Bool {
        switch language {
        case "en": return text.split(whereSeparator: \.isWhitespace).count >= 3
        case "ja": return text.unicodeScalars.contains { (0x3041...0x30FA).contains($0.value) } && text.count >= 3
        case "zh", "ko", "yue": return text.filter(\.isLetter).count >= 2
        default: return false
        }
    }

    private static func isCJK(_ c: Character) -> Bool {
        guard let v = c.unicodeScalars.first?.value else { return false }
        return (0x3000...0x30FF).contains(v) || (0x3400...0x4DBF).contains(v) || (0x4E00...0x9FFF).contains(v)
            || (0xF900...0xFAFF).contains(v) || (0xFF01...0xFF60).contains(v) || (0xFF66...0xFF9F).contains(v)
    }

    private static func isHangul(_ c: Character) -> Bool {
        guard let v = c.unicodeScalars.first?.value else { return false }
        return (0xAC00...0xD7AF).contains(v) || (0x1100...0x11FF).contains(v)
    }

    /// Tiếng Trung và Nhật viết liền, mô hình lại chèn dấu cách giữa các từ. Tiếng Hàn thì giữ.
    static func joinCJK(_ text: String) -> String {
        let all = Array(text)
        var out = ""
        for (i, c) in all.enumerated() {
            if c.isWhitespace, let last = out.last, isCJK(last), let next = all[(i + 1)...].first(where: { !$0.isWhitespace }), isCJK(next) { continue }
            out.append(c)
        }
        return out
    }

    static func split(_ text: String) -> [String] {
        let dense = text.contains { isCJK($0) || isHangul($0) }
        let most = dense ? 24 : 46, least = dense ? 8 : 16
        guard text.count > most else { return [text] }
        var out: [String] = []
        var now = ""
        for c in text {
            now.append(c)
            let stop = "。！？!?.,，、;；".contains(c) && now.count >= least
            let space = !dense && c == " " && now.count >= most
            if stop || space || (dense && now.count >= most + 6) {
                out.append(now.trimmingCharacters(in: .whitespaces))
                now = ""
            }
        }
        let rest = now.trimmingCharacters(in: .whitespaces)
        if !rest.isEmpty {
            if rest.count < least / 2, let last = out.popLast() { out.append(last + (dense ? "" : " ") + rest) } else { out.append(rest) }
        }
        return out
    }

    /// Mô hình tiếng Việt viết hoa hết, không dấu câu: "XIN CHÀO CÁC BẠN" thành "Xin chào các bạn".
    static func sentenceCase(_ text: String) -> String {
        let low = text.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased(with: Locale(identifier: "vi"))
        return low.prefix(1).uppercased() + low.dropFirst()
    }
}
