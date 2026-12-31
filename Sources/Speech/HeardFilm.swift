import CryptoKit
import Foundation
import Observation

/// Phụ đề máy tự nghe ra cho một phim: đọc tiếng trước chỗ đang xem, giữ các câu và các đoạn đã nghe,
/// cất lên đĩa để mở lại phim khỏi phải nghe lại. Phần nghe của `AutoSub.java`.
@MainActor
@Observable
final class HeardFilm {
    enum Kind: String, CaseIterable {
        case foreign = "ai"
        case vietnamese = "ai-vi"
        /// Phim Nhật nghe bằng mô hình riêng. Mỗi loại cất câu riêng, nên đổi qua lại để so là có ngay phần đã nghe.
        case moonshine = "ai-moon"
        case haas = "ai-haas"
        /// Nghe được nhiều tiếng nhưng phải được bảo trước là tiếng gì; để tự nhận thì hay bịa chữ.
        case nano = "ai-nano"
        /// Mỗi tiếng một gói nhẹ, tự nhận ra tiếng phim, không cần SenseVoice.
        case tiny = "ai-tiny"
        /// Máy chủ PikPak nghe hộ, cần tài khoản Premium.
        case pikpak = "ai-pikpak"
        /// PikPak vừa nghe vừa dịch sang tiếng Việt, không tốn lượt Gemini.
        case pikpakVi = "ai-pikpak-vi"
        /// Bộ nghe có sẵn của iPhone; `appleVi` thì dịch luôn bằng bộ dịch của iPhone.
        case apple = "ai-apple"
        case appleVi = "ai-apple-vi"

        var model: SpeechModel {
            switch self {
            case .foreign, .pikpak, .pikpakVi, .apple, .appleVi: return .senseVoice
            case .vietnamese: return .vietnamese
            case .moonshine: return .moonshine
            case .haas: return .haas
            case .nano: return .nano
            case .tiny: return SpeechModel.tinies.first(where: \.isReady) ?? .tinyJa
            }
        }

        /// Dùng được ngay: đã tải mô hình, hoặc không cần mô hình.
        @MainActor var isReady: Bool { isApple ? AppleSpeech.isOn : self == .tiny ? SpeechModel.tinies.contains { SpeechModels.shared.isReady($0) } : isPikPak || SpeechModels.shared.isReady(model) }
        var isApple: Bool { self == .apple || self == .appleVi }
        var isPikPak: Bool { self == .pikpak || self == .pikpakVi }
        var isJapanese: Bool { self == .moonshine || self == .haas }
        var isHeavy: Bool { self == .haas || self == .nano }

        func hears(_ language: String) -> Bool {
            switch self {
            case .foreign: return language != "vi"
            case .pikpak, .pikpakVi: return true
            case .vietnamese: return language == "vi"
            case .moonshine, .haas: return language == "ja"
            // Phim Trung để SenseVoice: lúc nhạc to nó nghe đúng hơn Nano (đo 24/12).
            case .tiny: return SpeechModel.tiny(for: language)?.isReady == true
            case .nano: return ["ja", "ko", "en", "vi"].contains(language)
            case .apple, .appleVi: return AppleSpeech.languages.contains(language)
            }
        }

        /// Tên ngắn của mô hình.
        var ear: String {
            switch self {
            case .foreign: return "SenseVoice"
            case .vietnamese: return "Zipformer"
            case .moonshine: return "Moonshine"
            case .haas: return "Haas-ja"
            case .nano: return "Cohere Nano"
            case .tiny: return "TinyASR"
            case .pikpak: return "PikPak"
            case .pikpakVi: return "PikPak dịch sang tiếng Việt"
            case .apple: return "iPhone"
            case .appleVi: return "iPhone dịch sang tiếng Việt"
            }
        }
    }

    /// Nơi lấy tiếng: hỏi lại mỗi lượt đọc vì link có thể đã hết hạn.
    struct Sound {
        let link: PlayLink
        var isHLS = false
        var read: SoundStart.Read?
        /// File nằm ngay trên máy: nghe hết phim, không cần chờ người xem.
        var isLocal = false
        /// Tiếng phải đợi phim tải tới (Telegram): im lâu là bình thường.
        var isSlow = false
        /// Phim trên trang web: anh có thể tắt việc nghe trước để đỡ tốn mạng.
        var isWeb = false
    }

    struct Line: Codable {
        let id: Int
        var start: Int64
        var end: Int64
        var text: String
        var vi: String?
    }

    private struct Saved: Codable {
        var lines: [Line]
        var done: [[Int64]]
        var language: String
        var fixed: Bool?
    }

    let kind: Kind
    private(set) var lines: [Line] = []
    /// Câu PikPak đang dịch dở, hiện ngay cho kịp phim. Không cất; xong câu thì vào `lines`.
    private(set) var draft: [Line] = []
    /// "ja", "zh", "yue", "ko", "en", "vi"; trống khi chưa chắc.
    private(set) var language = ""
    /// Tiếng do anh tự chọn, không phải máy đoán.
    private(set) var isFixed = false
    private(set) var problem: String?
    /// Đã thôi hẳn, chờ anh bấm "Thử nghe lại". Có `problem` mà chưa dừng hẳn là app còn tự thử.
    @ObservationIgnored private(set) var isStopped = false
    private(set) var isReading = false
    /// Các đoạn đã nghe, xếp theo giờ, không chồng nhau.
    private(set) var done: [ClosedRange<Int64>] = []

    @ObservationIgnored var onChange: (() -> Void)?

    @ObservationIgnored private let source: () async throws -> Sound
    @ObservationIgnored private let track: Int32?
    @ObservationIgnored private let file: URL
    @ObservationIgnored private var hearer: FilmEar?
    /// Đổi mỗi lần thay bộ nghe, để tin tới muộn của bộ cũ không lẫn vào.
    @ObservationIgnored private var ear = 0
    @ObservationIgnored private var sound: SoundReader?
    @ObservationIgnored private var opening: Task<Void, Never>?
    @ObservationIgnored private var run = 0
    @ObservationIgnored private var runFrom: Int64 = 0
    @ObservationIgnored private var readTo: Int64 = 0
    @ObservationIgnored private var isLocal = false
    /// Mục lục của phim MP4; cùng một phim thì lượt nào cũng dùng lại được.
    @ObservationIgnored private var index: [UInt8]?
    /// Quá lúc này mà chưa có thêm tiếng thì coi như lượt đọc bị treo.
    @ObservationIgnored private var stallAt = Date.distantFuture
    @ObservationIgnored private var patience = 25.0
    @ObservationIgnored private var failures = 0
    @ObservationIgnored private var retryAt = Date.distantPast
    @ObservationIgnored private var nextId = 0
    /// Phần đọc từ đĩa: hoá ra lần trước đoán nhầm tiếng thì bỏ, nghe lại.
    @ObservationIgnored private var old: (language: String, lines: Int, done: [ClosedRange<Int64>])?
    @ObservationIgnored private var position: Int64 = 0
    @ObservationIgnored private var movedAt = Date()
    private static let rest = 20.0
    @ObservationIgnored private var duration: Int64 = 0
    @ObservationIgnored private var lastSave = Date()
    @ObservationIgnored private var dirty = false
    /// Vì sao phần vừa nghe chưa cất được vào máy; cất được rồi thì là `nil`.
    private(set) var unsaved: String?

    /// Phim trên mạng: nghe trước tối đa 20 phút, còn dưới 12 phút mới đọc tiếp. Dừng hẳn giữa hai lượt vì máy chủ
    /// hay cắt kết nối để không.
    private var most: Int64 { kind.isPikPak ? 3 * 60_000 : staysNear ? 2 * 60_000 : 20 * 60_000 }
    private var least: Int64 { kind.isPikPak ? 90_000 : staysNear ? 75_000 : 12 * 60_000 }
    /// Phim web mà anh tắt nghe trước: chỉ nghe sát chỗ đang xem, vẫn đủ một phút cho phần chờ phụ đề.
    @ObservationIgnored private var staysNear = false
    /// Xin chỗ gửi tiếng lên PikPak, và câu báo hạn mức còn lại.
    @ObservationIgnored private let voice: (@Sendable () async throws -> PikPakVoice)?
    private(set) var quota = ""
    /// Tên riêng của phim, mỗi dòng một tên, để TinyASR viết cho đúng.
    @ObservationIgnored var names = ""

    /// `language`, `fixed`: tiếng phim đã biết từ bộ nghe trước, `fixed` là do anh chọn.
    init(_ kind: Kind, film: String, track: Int32?, language known: String = "", fixed: Bool = false,
         voice: (@Sendable () async throws -> PikPakVoice)? = nil, source: @escaping () async throws -> Sound) {
        self.kind = kind
        self.voice = voice
        self.track = track
        self.source = source
        file = Self.file(kind, film, track)
        if kind == .vietnamese { language = "vi" }
        if kind.isJapanese { language = "ja" }
        if kind == .nano || kind == .tiny || (kind == .foreign && fixed) {
            language = known
            isFixed = fixed
        }
        if kind.isApple {
            language = AppleSpeech.languages.contains(known) ? known : AppleSpeech.last
            isFixed = true
        }
        load()
    }

    // MARK: - Hỏi

    /// Phim nói tiếng Việt thì không cần dịch.
    var isVietnamese: Bool { kind == .vietnamese || language == "vi" }

    var isFinished: Bool { duration > 0 && end(from: 0) >= duration - 4000 }

    /// Nghe liền mạch tới đâu kể từ `place`.
    func end(from place: Int64) -> Int64 {
        done.first { $0.lowerBound <= place + 1000 && $0.upperBound > place }?.upperBound ?? place
    }

    /// Chữ có sẵn liền mạch tới đâu kể từ `place`, tính cả câu đang dịch dở.
    func ready(from place: Int64) -> Int64 {
        let until = end(from: place)
        guard let first = draft.first, let last = draft.last, first.start <= until + 3000 else { return until }
        return max(until, last.end)
    }

    /// Đã có câu nào phim chưa đi qua: PikPak trả chữ nhanh hơn phim chạy, nên có câu đầu là phát được.
    func hasWords(after place: Int64) -> Bool { lines.last.map { $0.end > place } == true || draft.contains { $0.end > place } }

    var status: String {
        if let problem { return problem }
        let heard = done.reduce(0) { $0 + $1.upperBound - $1.lowerBound }
        var text = "Đã nghe " + clock(heard) + " · \(lines.count) câu"
        if kind != .vietnamese, !language.isEmpty { text += " · " + Self.name(of: language) + " · " + kind.ear }
        if !isReading && isFinished { text += " · xong cả phim" }
        if !quota.isEmpty { text += " · " + quota }
        if let unsaved { text += " · " + unsaved }
        return text
    }

    nonisolated static func name(of language: String) -> String {
        switch language {
        case "zh": return "tiếng Trung"
        case "en": return "tiếng Anh"
        case "ja": return "tiếng Nhật"
        case "ko": return "tiếng Hàn"
        case "yue": return "tiếng Quảng Đông"
        case "vi": return "tiếng Việt"
        default: return Locale(identifier: "vi").localizedString(forLanguageCode: language)?.lowercased() ?? language
        }
    }

    // MARK: - Chạy

    /// Trình phát gọi đều đều, khoảng hai lần mỗi giây.
    func follow(_ place: Int64, of length: Int64) {
        if place != position { movedAt = Date() }
        position = place
        if length > 0 { duration = length }
        hearer?.follow(place)
        sound?.check(duration: duration)
        if dirty && Date().timeIntervalSince(lastSave) > 20 { save() }
        guard !isStopped, opening == nil, Date() >= retryAt else { return }

        // Phim đứng lâu: ngắt với máy chủ PikPak cho khỏi tốn hạn mức, phim chạy lại thì nối tiếp.
        if kind == .pikpakVi, Date().timeIntervalSince(movedAt) > Self.rest {
            if isReading { halt() }
            return
        }
        let covered = end(from: place)
        if isReading {
            // Máy đang bận mở mô hình nặng hay nghe câu dài thì không phải là hết tiếng.
            if hearer?.isWorking == true { stallAt = max(stallAt, Date().addingTimeInterval(patience)) }
            if Date() > stallAt { return stumbled("không có thêm tiếng") }
            let inside = place >= runFrom - 1000 && place <= readTo + 8000
            if covered <= place && !inside {
                read(from: place) // vừa tua tới chỗ chưa nghe
            } else if !isLocal && readTo - place > most {
                halt()
            } else if let next = done.first(where: { $0.lowerBound <= readTo && $0.upperBound > readTo + 10_000 }) {
                // Đọc tới đoạn đã nghe từ trước: nhảy qua.
                halt()
                readTo = next.upperBound
            }
            return
        }
        guard duration > 0 else {
            if covered <= place { read(from: place) }
            return
        }
        if covered < duration - 4000 {
            if isLocal || covered - place < least { read(from: covered) }
        } else if isLocal, let hole = firstHole() {
            read(from: hole) // bật giữa phim: nghe nốt phần đầu
        }
    }

    func close() {
        opening?.cancel()
        opening = nil
        hearer?.close()
        if hearer != nil && kind.isHeavy { PickedEar.heavy(false) }
        hearer = nil
        sound?.stop()
        sound = nil
        isReading = false
        onChange = nil
        save()
    }

    func retry() {
        problem = nil
        isStopped = false
        retryAt = .distantPast
        failures = 0
    }

    private func firstHole() -> Int64? {
        var at: Int64 = 0
        for part in done {
            if part.lowerBound > at + 2000 { return at }
            at = max(at, part.upperBound)
        }
        return nil
    }

    private func halt() {
        hearer?.pause()
        sound?.stop()
        sound = nil
        isReading = false
        run += 1
        if !draft.isEmpty {
            draft = []
            onChange?()
        }
    }

    private func read(from place: Int64) {
        halt()
        run += 1
        let mine = run
        runFrom = place
        readTo = place
        isReading = true
        if kind.isPikPak { PikPakTrace.shared.begin() }
        // Xin chỗ gửi cùng lúc với mở tiếng, đừng làm lần lượt.
        let node = hearer == nil && kind.isPikPak ? voice.map { ask in (first: Task { try await ask() }, ask: ask) } : nil
        opening = Task {
            defer { opening = nil }
            do {
                let asked = Date()
                let from = try await source()
                if kind.isPikPak { PikPakTrace.shared.note("hỏi link phim: \(Int(Date().timeIntervalSince(asked) * 1000)) mili giây") }
                let start = await SoundStart.find(from.link, wanted: place, isHLS: from.isHLS, track: track, read: from.read, index: index)
                guard !Task.isCancelled, mine == run else { return }
                index = start.index ?? index
                isLocal = from.isLocal && !kind.isPikPak // tốn hạn mức tháng: chỉ nghe tới chỗ sắp xem
                staysNear = from.isWeb && !Options.hearsWebAhead
                patience = from.isSlow ? 180 : 25
                stallAt = Date().addingTimeInterval(patience)
                let reader = try SoundReader(start.link ?? from.link, start: start, track: start.link == nil ? track : nil, origin: from.link.url)
                sound = reader
                if kind.isPikPak {
                    PikPakTrace.shared.mark(.sound)
                    if start.link == nil { PikPakTrace.shared.source(from.isHLS ? "HLS" : start.base > 0 ? "phim gốc, nhảy thẳng tới chỗ xem" : "phim gốc, phải đọc từ đầu phim") }
                }
                if hearer == nil, kind.isPikPak {
                    guard let node else { throw NasError("phim này không nằm trong kho PikPak") }
                    ear += 1
                    let own = ear
                    // Lượt đầu dùng chỗ gửi đã xin sẵn từ lúc còn đang mở tiếng; các lượt sau xin mới.
                    let ready = OnceVoice(node.first, node.ask)
                    hearer = PikPakEar(translates: kind == .pikpakVi, ask: { try await ready.take() }, quota: { [weak self] text in
                        Task { @MainActor in if self?.ear == own { self?.quota = text } }
                    }, report: { [weak self] event in
                        Task { @MainActor in if self?.ear == own { self?.received(event) } }
                    })
                }
                if hearer == nil, kind.isApple {
                    ear += 1
                    let own = ear
                    AppleTrace.shared.begin("\(kind == .appleVi ? "nghe và dịch" : "chỉ nghe"), \(Self.name(of: language)), bắt đầu ở giây \(place / 1000) của phim")
                    hearer = AppleSpeech.ear(language, told: { [weak self] text in
                        Task { @MainActor in if self?.ear == own { self?.quota = text } }
                    }, report: { [weak self] event in
                        Task { @MainActor in if self?.ear == own { self?.received(event) } }
                    })
                    if hearer == nil { throw NasError("Bộ nghe của iPhone cần iOS 26 trở lên.") }
                }
                if hearer == nil {
                    let denoises = UserDefaults.standard.object(forKey: "ai.denoise") as? Bool ?? true
                    if kind.isHeavy { PickedEar.heavy(true) }
                    // Tiếng Anh do máy đoán thì vẫn để nghe tự đoán, lỡ nhầm còn sửa được.
                    let spoken = kind == .foreign && language == "en" && !isFixed ? "" : language
                    ear += 1
                    let own = ear
                    hearer = Hearer(kind == .tiny ? .tinyToOpen(for: spoken) : kind.model, language: spoken, denoises: denoises, names: names) { [weak self] event in
                        Task { @MainActor in if self?.ear == own { self?.received(event) } }
                    }
                }
                if kind.isPikPak { PikPakTrace.shared.start(kind.ear, at: place) }
                hearer?.hear(reader, run: mine, from: max(0, place - 300))
            } catch {
                guard !Task.isCancelled, mine == run else { return }
                stumbled(errorText(error) ?? "bị ngắt")
            }
        }
    }

    private func received(_ event: Hearer.Event) {
        switch event {
        case let .heard(id, cues, from, to):
            // Tin của lượt đọc cũ tới muộn vẫn đúng giờ, nên câu thì vẫn nhận.
            if id == run {
                readTo = max(readTo, to)
                stallAt = Date().addingTimeInterval(patience)
            }
            if to - from > 5000 {
                failures = 0
                problem = nil // mạng có lại, nghe tiếp được rồi
            }
            for cue in cues { insert(cue) }
            if !cues.isEmpty { draft.removeAll { $0.start < to } }
            mark(from, to)
            dirty = true
            onChange?()
        case let .language(code):
            language = code
            if let old, !old.language.isEmpty, old.language != code {
                lines.removeAll { $0.id < old.lines }
                for part in old.done { unmark(part) }
            }
            old = nil
            lines.removeAll { SpeechText.isNoise($0.text, in: code) }
            dirty = true
            onChange?()
        case let .redone(cues, from, to):
            lines.removeAll { $0.start >= from && $0.start < to }
            for cue in cues { insert(cue) }
            dirty = true
            onChange?()
        case let .draft(id, cues):
            guard id == run else { return }
            stallAt = Date().addingTimeInterval(patience)
            draft = cues.enumerated().map { Line(id: -1 - $0, start: $1.start, end: $1.end, text: $1.text, vi: $1.vi) }
            onChange?()
        case let .ended(id, at):
            guard id == run else { return }
            halt()
            readTo = max(readTo, at)
            if duration <= 0 || at >= duration - 4000 {
                // Tiếng có thể ngắn hơn hình vài giây: coi như đã nghe tới cuối.
                if duration > 0 { mark(min(at, duration - 1), duration) }
                save()
                onChange?()
            } else if at - runFrom < 5000 {
                stumbled("đọc tiếng bị ngắt")
            }
        case let .failed(text):
            halt()
            // Luồng nghe đã dừng hẳn; "Thử nghe lại" sẽ mở luồng mới.
            hearer?.close()
            hearer = nil
            if kind.isHeavy { PickedEar.heavy(false) }
            isStopped = true
            problem = "Chưa nghe được: " + text
            onChange?()
        }
    }

    private static let mostFailures = 15
    static func pause(after failures: Int) -> Double { min(120, 20 * Double(failures - 3)) }

    private func stumbled(_ why: String) {
        halt()
        failures += 1
        // Tiếng hết sớm hơn hình (đoạn chữ cuối phim để im): đã nghe gần trọn phim, hỏi lại hai lần vẫn im
        // thì coi như xong, đừng báo lỗi.
        if failures >= 3, duration > 120_000, readTo >= duration - min(180_000, duration / 20), end(from: max(0, readTo - 5000)) >= readTo {
            mark(readTo, duration)
            dirty = true
            save()
            onChange?()
            return
        }
        retryAt = Date().addingTimeInterval(Double(failures) * 3)
        if failures >= 4 {
            // Thường là mất mạng: vẫn thử lại, thưa dần tới hai phút một lần; chừng 20 phút không được mới thôi.
            retryAt = Date().addingTimeInterval(Self.pause(after: failures))
            isStopped = failures >= Self.mostFailures
            problem = "Không đọc trước được tiếng phim (\(why))." + (isStopped ? "" : " App vẫn tự thử lại.")
            onChange?()
        }
    }

    private func insert(_ cue: Cue) {
        var i = lines.count
        while i > 0 && lines[i - 1].start > cue.start { i -= 1 }
        func covers(_ a: Line) -> Bool {
            let both = min(a.end, cue.end) - max(a.start, cue.start)
            return both > 0 && both > min(a.end - a.start, cue.end - cue.start) / 2
        }
        // Nghe lại chỗ cũ: câu mới thay câu cũ.
        if i > 0 && covers(lines[i - 1]) {
            i -= 1
            lines.remove(at: i)
        }
        if i < lines.count && covers(lines[i]) { lines.remove(at: i) }
        var end = cue.end
        if kind.isPikPak {
            // Máy chủ kéo câu ngắn cho đủ một giây, không để ý câu sau: cắt cho khỏi chồng.
            if i > 0, lines[i - 1].end > cue.start { lines[i - 1].end = max(cue.start, lines[i - 1].start + 1) }
            if i < lines.count, end > lines[i].start { end = max(cue.start + 1, lines[i].start) }
        }
        lines.insert(Line(id: nextId, start: cue.start, end: end, text: cue.text, vi: cue.vi), at: i)
        nextId += 1
    }

    private func mark(_ from: Int64, _ to: Int64) {
        guard to > from else { return }
        var low = from, high = to
        var out: [ClosedRange<Int64>] = []
        for part in done {
            if part.upperBound < low - 500 || part.lowerBound > high + 500 {
                out.append(part)
            } else {
                low = min(low, part.lowerBound)
                high = max(high, part.upperBound)
            }
        }
        out.append(low...high)
        done = out.sorted { $0.lowerBound < $1.lowerBound }
    }

    private func unmark(_ part: ClosedRange<Int64>) {
        done = done.flatMap { one -> [ClosedRange<Int64>] in
            guard one.overlaps(part) else { return [one] }
            var rest: [ClosedRange<Int64>] = []
            if one.lowerBound < part.lowerBound { rest.append(one.lowerBound...part.lowerBound) }
            if one.upperBound > part.upperBound { rest.append(part.upperBound...one.upperBound) }
            return rest
        }
    }

    /// Anh chọn phim nói tiếng gì (trống là để máy tự nhận): bỏ phần đã nghe, nghe lại.
    func speak(_ code: String) {
        halt()
        opening?.cancel()
        hearer?.close()
        hearer = nil
        ear += 1
        lines = []
        done = []
        old = nil
        language = code
        isFixed = !code.isEmpty
        retry()
        retryAt = .distantPast
        dirty = false
        try? FileManager.default.removeItem(at: file)
        onChange?()
    }

    /// Anh vừa chỉ lại tiếng phim: bỏ phần các bộ kia nghe theo tiếng sai, để lần sau mở lại không dùng nhầm.
    static func forget(_ film: String, _ track: Int32?, keeping language: String) {
        for kind in [Kind.moonshine, .haas, .nano, .tiny, .pikpak, .pikpakVi, .apple, .appleVi] where !(kind.isJapanese && language == "ja") {
            try? FileManager.default.removeItem(at: file(kind, film, track))
        }
    }

    // MARK: - Bản dịch và cất giữ

    func keep(_ translations: [Int: String]) {
        for i in lines.indices { if let text = translations[lines[i].id], !text.isEmpty { lines[i].vi = text } }
        dirty = true
    }

    private static let folder = URL.applicationSupportDirectory.appending(path: "nghe")

    private static func file(_ kind: Kind, _ film: String, _ track: Int32?) -> URL {
        // Đổi bản mô hình hay cách nghe thì cất riêng, để phim cũ được nghe lại.
        let tag = kind == .tiny ? "ai-tiny2" : kind == .haas && (SpeechModel.haas.active?.n ?? 1) >= 2 ? "ai-haas-" + (SpeechModel.haas.active?.name ?? "") : kind.rawValue
        let name = tag + "|" + film + (track.map { "|\($0)" } ?? "")
        return folder.appending(path: SHA256.hash(data: Data(name.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined() + ".json")
    }

    /// Phim này đã nghe từ trước, mở lại thì bật luôn. Theo bộ nghe đang chọn, không theo bộ lần trước: bộ đó có thể
    /// đã bị bỏ vì thiếu RAM.
    static func known(_ film: String) -> (kind: Kind, language: String)? {
        let had = Kind.allCases.filter { FileManager.default.fileExists(atPath: file($0, film, nil).path) }
        // Lần gần nhất để PikPak dịch: mở lại đúng bản đó, đừng đổi sang bộ nghe khác rồi nghe lại từ đầu.
        func date(_ kind: Kind) -> Date { (try? FileManager.default.attributesOfItem(atPath: file(kind, film, nil).path)[.modificationDate] as? Date) ?? .distantPast }
        func spoken(_ kind: Kind) -> String {
            guard let data = try? Data(contentsOf: file(kind, film, nil)), let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return "" }
            return saved.language
        }
        let newest = had.max(by: { date($0) < date($1) })
        if newest == .pikpakVi { return (.pikpakVi, "") }
        if let newest, newest.isApple, AppleSpeech.isOn { return (newest, spoken(newest)) }
        guard let first = had.first(where: { !$0.isApple || AppleSpeech.isOn }) else { return nil }
        var language = had.contains(where: \.isJapanese) ? "ja" : ""
        if had.contains(.nano), !spoken(.nano).isEmpty { language = spoken(.nano) }
        if language.isEmpty, had.contains(.apple) { language = spoken(.apple) }
        if language.isEmpty, had.contains(.tiny) { language = spoken(.tiny) }
        if language.isEmpty { return (first == .tiny || first == .foreign ? PickedEar.first : first, "") }
        // Bộ đang chọn chưa nghe được tiếng này mà lần trước TinyASR nghe được: dùng lại bản đó.
        if had.contains(.tiny), Kind.tiny.hears(language), !PickedEar.best(for: language).isReady { return (.tiny, language) }
        if language == "vi" { return (PickedEar.vietnamese, "vi") }
        return (PickedEar.best(for: language), language)
    }

    private func load() {
        guard let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return }
        if kind == .nano || kind == .tiny || isFixed {
            // Lần trước nghe bằng tiếng khác: phần đó là chữ bịa, nghe lại từ đầu.
            guard language.isEmpty || saved.language == language else { return }
            language = saved.language
            isFixed = isFixed || saved.fixed == true
        }
        // Bản 17, 18 cất nhầm bản dịch thành lời gốc, dồn dòng dài và lệch giờ: nghe lại.
        if kind == .pikpakVi, saved.language == "vi" { return }
        lines = saved.lines
        done = saved.done.compactMap { $0.count == 2 && $0[0] < $0[1] ? $0[0]...$0[1] : nil }
        nextId = (lines.map(\.id).max() ?? -1) + 1
        if kind.isPikPak { language = saved.language }
        if kind == .foreign {
            language = saved.language
            isFixed = saved.fixed ?? false
            old = (language, nextId, done)
        }
        lines.removeAll { SpeechText.isNoise($0.text, in: language) }
    }

    private func save() {
        guard dirty, !lines.isEmpty else { return }
        dirty = false
        lastSave = Date()
        let saved = Saved(lines: lines, done: done.map { [$0.lowerBound, $0.upperBound] }, language: language,
                          fixed: isFixed ? true : nil)
        do {
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(saved).write(to: file, options: .atomic)
            if unsaved != nil { unsaved = nil }
        } catch {
            dirty = true // lát nữa cất lại
            let why = Self.whyUnsaved(error)
            if unsaved == nil { Toasts.shared.show(why.prefix(1).uppercased() + why.dropFirst() + ". Mở lại phim sẽ phải nghe lại.") }
            unsaved = why
        }
    }

    static func whyUnsaved(_ error: Error) -> String {
        (error as? CocoaError)?.code == .fileWriteOutOfSpace ? "máy hết chỗ, chưa cất được phụ đề AI" : "chưa cất được phụ đề AI vào máy"
    }

    #if DEBUG
    /// Bài thử: chỗ cất bị chiếm thì có báo không, thông rồi có cất lại không.
    func savesAfterTrouble() throws -> (told: Bool, healed: Bool) {
        lines = [Line(id: 0, start: 0, end: 1000, text: "Thử")]
        dirty = true
        try FileManager.default.createDirectory(at: file.appending(path: "x"), withIntermediateDirectories: true)
        save()
        let told = unsaved != nil && dirty
        try FileManager.default.removeItem(at: file)
        save()
        let healed = unsaved == nil && !dirty && FileManager.default.fileExists(atPath: file.path)
        try? FileManager.default.removeItem(at: file)
        return (told, healed)
    }
    #endif
}

/// Chỗ gửi xin trước, chỉ dùng một lần; hỏi nữa thì xin mới.
private actor OnceVoice {
    private var first: Task<PikPakVoice, Error>?
    private let ask: @Sendable () async throws -> PikPakVoice

    init(_ first: Task<PikPakVoice, Error>, _ ask: @escaping @Sendable () async throws -> PikPakVoice) { (self.first, self.ask) = (first, ask) }

    func take() async throws -> PikPakVoice {
        guard let task = first else { return try await ask() }
        first = nil
        return try await task.value
    }
}
