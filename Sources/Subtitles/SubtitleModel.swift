import CryptoKit
import Foundation
import Observation

/// Phụ đề của phim đang mở, từ file rời hoặc do máy tự nghe (`HeardFilm`): tìm, tự bật, dịch trước khoảng 15 phút,
/// đưa câu lên hình đúng lúc.
@MainActor
@Observable
final class SubtitleModel {
    struct Choice: Identifiable {
        enum Source {
            case entry(LibraryEntry)
            /// Đã tải từ SubtitleCat, cất trên máy.
            case saved(URL)
            /// Của trang web đang xem.
            case web(WebSubtitle, [String: String])
        }

        let id: String
        let name: String
        let source: Source
        /// Tên khớp với phim, không phải chỉ nằm cùng thư mục.
        let belongs: Bool
        /// Dòng nhỏ dưới tên: phụ đề lấy từ đâu.
        var detail = ""

        var savedFile: URL? { if case let .saved(file) = source { return file } else { return nil } }

        init(_ entry: LibraryEntry, belongs: Bool) {
            id = entry.id
            name = entry.name
            source = .entry(entry)
            self.belongs = belongs
        }

        init(web one: WebSubtitle, headers: [String: String]) {
            id = "web:" + one.url
            name = one.title
            source = .web(one, headers)
            belongs = true
            detail = "Của trang web"
        }

        init(saved file: URL) {
            id = "saved:" + file.lastPathComponent
            (name, detail) = SavedSubtitles.label(file.lastPathComponent)
            source = .saved(file)
            belongs = true
        }
    }

    private(set) var choices: [Choice] = []
    private(set) var selected: String?
    private(set) var isLoading = false
    /// Tiếng của file đang bật ("vi", "en"...).
    private(set) var language = ""
    private(set) var engine: Translators.Engine?
    private(set) var note: String?
    /// Đang bật phụ đề AI.
    private(set) var heard: HeardFilm?
    /// Câu đang hiện.
    private(set) var original = ""
    private(set) var translated = ""
    /// Bản B khi so sánh hai phụ đề, và câu đang hiện của nó.
    private(set) var second: String?
    private(set) var secondText = ""
    var isComparing: Bool { second != nil }
    /// Có ít nhất một file nữa để đặt cạnh bản đang bật.
    var canCompare: Bool { choices.count > 1 || (heard != nil && !choices.isEmpty) }
    /// Bảng tên riêng của thư mục phim này.
    private(set) var names: [FixedName] = []
    /// Câu gần nhất đã hiện, để chép tên từ đó.
    @ObservationIgnored private(set) var lastSeen: (original: String, translated: String) = ("", "")

    var translates = UserDefaults.standard.bool(forKey: "subtitle.translate") {
        didSet {
            UserDefaults.standard.set(translates, forKey: "subtitle.translate")
            startTranslating()
        }
    }
    var showsOriginal = UserDefaults.standard.object(forKey: "subtitle.original") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showsOriginal, forKey: "subtitle.original") }
    }

    /// Chữ hiện muộn hơn (dương) hay sớm hơn (âm) bao nhiêu mili giây. Phụ đề có sẵn trong phim thì trình phát áp vào VLC.
    var offset: Int64 = 0 {
        didSet {
            let clean = min(SubtitleOffset.most, max(-SubtitleOffset.most, offset))
            if clean != offset { offset = clean }
            guard offset != oldValue, !isRestoring else { return }
            SubtitleOffset.save(offset, offsetName)
            render()
        }
    }
    @ObservationIgnored private var isRestoring = false
    private var offsetName: String { film + "|" + (selected ?? (heard != nil ? "ai" : "trong phim")) }

    private func restoreOffset() {
        isRestoring = true
        offset = film.isEmpty ? 0 : SubtitleOffset.load(offsetName)
        isRestoring = false
    }

    /// Bản dịch do PikPak gửi kèm lời nghe được: không gọi Gemini hay Groq.
    var isTranslatedByPikPak: Bool { heard?.kind == .pikpakVi }

    var canTranslate: Bool { (heard.map { !$0.isVietnamese } ?? false) || (selected != nil && !cues.isEmpty && language != "vi") }

    /// Trình phát cho biết lấy tiếng phim ở đâu; đặt trước khi mở phim.
    @ObservationIgnored var soundSource: (() async throws -> HeardFilm.Sound)?
    /// Có khi phim nằm trong kho PikPak: xin chỗ gửi tiếng cho phụ đề AI của PikPak.
    @ObservationIgnored var pikPakVoice: (@Sendable () async throws -> PikPakVoice)?
    /// Vừa tự đổi sang bộ nghe đã chọn: trình phát chờ chữ lại từ đầu.
    @ObservationIgnored var onSwitch: (() -> Void)?
    /// Rãnh tiếng anh tự chọn trong phim; `nil` là rãnh mặc định.
    @ObservationIgnored private var track: Int32?
    @ObservationIgnored private var film = ""
    @ObservationIgnored private var namesKey = ""
    @ObservationIgnored private var lastFollow = Date.distantPast
    /// Bộ dịch đã dừng hẳn (hết lượt, thiếu khoá): đừng bắt phim chờ bản dịch nữa.
    @ObservationIgnored private var gaveUp = false
    /// Gửi dịch từ lúc nào mà tới giờ chưa có câu nào về; `nil` là đang dịch êm.
    @ObservationIgnored private var askedAt: Date?

    /// Bộ dịch im hoặc báo lỗi quá lâu: phim cứ chạy, bản dịch về sau vẫn hiện.
    nonisolated static func isStuck(since asked: Date?, now: Date = Date()) -> Bool { asked.map { now.timeIntervalSince($0) > 30 } ?? false }

    @ObservationIgnored private let catalog: Catalog
    @ObservationIgnored let translators: Translators
    private var cues: [Cue] = []
    /// Mã của từng câu. Câu AI được chèn thêm vào giữa nên không dùng thứ tự làm mã được.
    @ObservationIgnored private var ids: [Int] = []
    @ObservationIgnored private var done: [Int: String] = [:]
    @ObservationIgnored private var tries: [Int: Int] = [:]
    /// Giờ của phim, và giờ tính theo phụ đề (đã trừ phần lệch).
    @ObservationIgnored private var filmTime: Int64 = 0
    @ObservationIgnored private var position: Int64 = 0
    /// Câu PikPak dịch xong khi phim vừa đi qua: giữ lại tới giờ này.
    @ObservationIgnored private var late: [Int: Int64] = [:]
    @ObservationIgnored private var seenId = -1
    @ObservationIgnored private var shown: [Int] = []
    @ObservationIgnored private var secondCues: [Cue] = []
    @ObservationIgnored private var secondOffset: Int64 = 0
    @ObservationIgnored private var secondLoading: Task<Void, Never>?
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var working: Task<Void, Never>?
    @ObservationIgnored private var cacheFile: URL?

    private static let ahead: Int64 = 15 * 60_000

    init(catalog: Catalog, translators: Translators) {
        self.catalog = catalog
        self.translators = translators
    }

    // MARK: - Tìm và bật

    /// `folder`: mọi mục cùng thư mục với phim. Phụ đề đã tải cho phim này đứng đầu, rồi tới file trùng tên
    /// (tiếng Việt trước); có thì bật luôn.
    func open(for item: PlayItem, folder: [LibraryEntry]) {
        close()
        film = item.id
        namesKey = NameList.key(item)
        names = NameList.load(namesKey)
        restoreOffset()
        track = nil
        let onlyFilm = folder.filter(\.isVideo).count == 1
        let found = folder.filter(\.isSubtitle).map {
            Choice($0, belongs: onlyFilm || SubtitleMatch.belongs($0.name, to: item.name, near: true))
        }
        choices = SavedSubtitles.list(item).map { Choice(saved: $0) }
            + (item.subs ?? []).map { Choice(web: $0, headers: item.headers ?? [:]) }
            + found.filter(\.belongs).sorted { SubtitleMatch.rank($0.name) < SubtitleMatch.rank($1.name) }
            + found.filter { !$0.belongs }
        if let first = choices.first, first.belongs {
            select(first.id)
        } else if let known = HeardFilm.known(film), known.kind.isReady {
            hear(known.kind, language: known.language)
        }
    }

    /// Phụ đề vừa tải: cất cho phim này rồi bật luôn. `asMain`: để dịch khi xem, nên phải là bản A.
    func add(_ data: Data, name: String, ext: String = "srt", for item: PlayItem, asMain: Bool = false) throws {
        bring(try SavedSubtitles.save(data, name: name, ext: ext, for: item), asMain: asMain)
    }

    /// Anh chọn một file trong thư mục phụ đề cho phim này.
    func use(_ file: URL, for item: PlayItem) {
        SavedSubtitles.tie(file, to: item)
        bring(file)
    }

    private func bring(_ file: URL, asMain: Bool = false) {
        let choice = Choice(saved: file)
        if let at = choices.firstIndex(where: { $0.id == choice.id }) { choices[at] = choice } else { choices.insert(choice, at: 0) }
        // Đang so sánh thì bản mới đứng vào chỗ B, giữ bản A.
        if isComparing && !asMain && choice.id != selected { compare(with: choice.id) } else { select(choice.id) }
    }

    func removeSaved(_ choice: Choice) {
        guard let file = choice.savedFile else { return }
        do {
            try SavedSubtitles.remove(file)
            forget(file)
        } catch { note = "Chưa xoá được: " + (errorText(error) ?? "bị ngắt") }
    }

    /// File vừa bị xoá khỏi thư mục phụ đề.
    func forget(_ file: URL) {
        let id = Choice(saved: file).id
        if second == id { compare(with: nil) }
        if selected == id { select(nil) }
        choices.removeAll { $0.id == id }
    }

    /// File vừa đổi tên: đang hiện thì vẫn hiện tiếp.
    func renamed(_ old: URL, _ new: URL) {
        let was = Choice(saved: old).id, now = Choice(saved: new)
        guard let at = choices.firstIndex(where: { $0.id == was }) else { return }
        choices[at] = now
        if selected == was { selected = now.id }
        if second == was { second = now.id }
    }

    // MARK: - So sánh hai bản

    /// Bật: giữ bản đang xem làm A, lấy file kế tiếp làm B. Tắt: còn lại bản A.
    func toggleCompare() {
        if isComparing { return compare(with: nil) }
        if selected == nil && heard == nil { select(choices.first?.id) }
        compare(with: choices.first { $0.id != selected }?.id)
    }

    /// Bấm một file trong bảng Phụ đề.
    func choose(_ id: String) {
        guard isComparing else { return select(id) }
        if id == selected { swap() } else { compare(with: id) }
    }

    func swap() {
        guard let a = selected, let b = second else { return }
        select(b)
        compare(with: a)
    }

    private func compare(with id: String?) {
        secondLoading?.cancel()
        second = id
        secondCues = []
        secondText = ""
        guard let id, let source = choices.first(where: { $0.id == id })?.source else { return second = nil }
        secondOffset = SubtitleOffset.load(film + "|" + id)
        secondLoading = Task {
            do {
                let (read, _) = await SubtitleFile.read(try await load(source))
                guard !Task.isCancelled else { return }
                if read.isEmpty { note = "File của bản B trống hoặc không đọc được." }
                secondCues = read
                render()
            } catch {
                if !Task.isCancelled { note = "Chưa tải được bản B: " + (errorText(error) ?? "bị ngắt") }
            }
        }
    }

    private func load(_ source: Choice.Source) async throws -> Data {
        switch source {
        case let .entry(entry): return try await catalog.data(of: entry, limit: SubtitleFile.maxBytes)
        case let .saved(file): return try Data(contentsOf: file)
        case let .web(one, headers): return try await WebSubtitles.load(one, headers: headers)
        }
    }

    func close() {
        select(nil)
        choices = []
        names = []
        lastSeen = ("", "")
        film = ""
    }

    /// Trình phát gọi đều đều để bộ nghe biết đang xem tới đâu.
    func follow(_ place: Int64, of duration: Int64) {
        guard let heard, Date().timeIntervalSince(lastFollow) > 0.5 else { return }
        lastFollow = Date()
        heard.follow(place, of: duration)
    }

    func select(_ id: String?) {
        compare(with: nil)
        loading?.cancel()
        working?.cancel()
        heard?.close()
        heard = nil
        gaveUp = false
        selected = id
        cues = []
        ids = []
        done = [:]
        tries = [:]
        shown = []
        language = ""
        engine = nil
        note = nil
        original = ""
        translated = ""
        cacheFile = nil
        isLoading = false
        restoreOffset()
        guard let source = choices.first(where: { $0.id == id })?.source else { return }
        isLoading = true
        loading = Task {
            do {
                let (read, spoken) = await SubtitleFile.read(try await load(source))
                guard !Task.isCancelled else { return }
                isLoading = false
                if read.isEmpty {
                    note = "File phụ đề này trống hoặc không đọc được."
                    return
                }
                cues = read
                ids = Array(read.indices)
                language = spoken
                loadCache()
                render()
                startTranslating()
            } catch {
                guard !Task.isCancelled else { return }
                isLoading = false
                note = "Chưa tải được phụ đề: " + (errorText(error) ?? "bị ngắt")
            }
        }
    }

    // MARK: - Phụ đề AI

    /// Bật máy nghe cho phim này.
    func hear(_ kind: HeardFilm.Kind, language: String = "", fixed: Bool = false) {
        // Đang so sánh thì phụ đề AI đứng vào chỗ A, giữ bản B.
        let beside = second
        select(nil)
        defer { if let beside, heard != nil { compare(with: beside) } }
        guard let soundSource, !film.isEmpty else { return }
        if kind == .appleVi { AppleTranslate.shared.restart() }
        // Hai nguồn tiếng cất riêng, để bật qua tắt lại là so được ngay.
        let name = kind.isPikPak && Options.sendsOriginal ? film + "|goc" : film
        let new = HeardFilm(kind, film: name, track: track, language: language, fixed: fixed, voice: pikPakVoice, source: soundSource)
        new.names = String(names.map(\.original).joined(separator: "\n").prefix(1500))
        new.onChange = { [weak self] in self?.heardMore() }
        heard = new
        late = [:]
        seenId = new.lines.map(\.id).max() ?? -1
        restoreOffset()
        for line in new.lines { if let text = line.vi { done[line.id] = text } }
        heardMore()
        startTranslating()
    }

    /// Vừa đổi nguồn tiếng gửi lên PikPak.
    func sourceChanged() -> Bool {
        guard let now = heard, now.kind.isPikPak else { return false }
        hear(now.kind, language: now.language)
        return true
    }

    /// Anh chọn phim nói tiếng gì; trống là để máy tự nhận.
    func speak(_ code: String) {
        guard let now = heard, !now.isVietnamese || now.kind == .tiny || now.kind.isApple else { return }
        if now.kind.isApple {
            // Bộ nghe của iPhone không tự nhận ra tiếng: anh chọn tiếng nào thì nghe tiếng đó.
            guard AppleSpeech.languages.contains(code) else { return }
            AppleSpeech.last = code
            now.speak(code)
            return startTranslating()
        }
        if now.kind == .tiny, code.isEmpty || now.kind.hears(code) || !HeardFilm.Kind.foreign.isReady {
            HeardFilm.forget(film, track, keeping: code)
            now.speak(code)
            return startTranslating()
        }
        if now.kind.isJapanese, code == "ja" {
            HeardFilm.forget(film, track, keeping: code)
            now.speak(code)
            return startTranslating()
        }
        if now.kind != .foreign { hear(.foreign) }
        HeardFilm.forget(film, track, keeping: code)
        heard?.speak(code)
    }

    /// Anh vừa chọn bộ nghe khác: đổi luôn cho phim đang nghe nếu bộ đó nghe được tiếng phim. Chưa biết tiếng thì
    /// cứ nghe tiếp, nhận ra rồi tự đổi. Trả về true khi vừa đổi.
    func pick(_ kind: HeardFilm.Kind) -> Bool {
        guard let now = heard else { return false }
        var next = PickedEar.best(for: now.language)
        if now.isVietnamese {
            next = PickedEar.vietnamese
        } else if now.language.isEmpty {
            // Hai bộ chỉ nghe tiếng Nhật: anh chọn nghĩa là phim Nhật.
            next = kind.isJapanese ? kind : PickedEar.first
        }
        guard next != now.kind, next.isReady else { return false }
        hear(next, language: now.language, fixed: now.isFixed)
        return true
    }

    /// Đổi rãnh tiếng: nghe lại theo rãnh mới. Rãnh khác có thể là tiếng khác nên nhận lại từ đầu.
    func use(track id: Int32) {
        track = id
        guard let now = heard else { return }
        if now.kind == .nano && !now.isVietnamese { hear(.foreign) } else if now.kind == .tiny { hear(.tiny) } else { hear(now.kind, language: now.language) }
    }

    private func heardMore() {
        guard let heard else { return }
        let spoken = heard.language, better = PickedEar.best(for: spoken)
        if heard.kind == .foreign, better != .foreign {
            // SenseVoice vừa nhận ra tiếng phim, mà anh đã chọn bộ nghe khác nghe được tiếng này.
            Task { [weak self] in
                guard let self, self.heard === heard, heard.language == spoken else { return }
                hear(better, language: spoken, fixed: heard.isFixed)
                onSwitch?()
            }
        }
        // TinyASR nhận ra tiếng phim mà chưa có gói cho tiếng đó: đổi sang bộ đã tải nghe được tiếng này.
        if heard.kind == .tiny, !spoken.isEmpty, !heard.kind.hears(spoken), ["ja", "zh", "yue", "ko", "en", "vi"].contains(spoken),
           let other = [HeardFilm.Kind.haas, .moonshine, .foreign, .vietnamese].first(where: { $0.isReady && $0.hears(spoken) }) {
            Task { [weak self] in
                guard let self, self.heard === heard, heard.language == spoken else { return }
                hear(other, language: spoken, fixed: heard.isFixed)
                onSwitch?()
            }
        }
        language = String(heard.language.prefix(2)) // "yue" thành "yu"
        var lines = heard.lines
        if !heard.draft.isEmpty { lines = (lines + heard.draft).sorted { $0.start < $1.start } }
        if isTranslatedByPikPak { for line in lines { if let text = line.vi { done[line.id] = text } } }
        ids = lines.map(\.id)
        // Chữ ở lại thêm một chút sau khi nói xong, nhưng không đè câu sau.
        let newest = lines.map(\.id).max() ?? -1
        for line in lines where isTranslatedByPikPak && line.id > seenId && line.end + 800 < position + 1500 && line.start > position - 8000 {
            late[line.id] = position + 1500
        }
        seenId = max(seenId, newest)
        cues = lines.indices.map { i in
            let next = i + 1 < lines.count ? lines[i + 1].start : Int64.max
            var end = max(lines[i].end, min(lines[i].end + 800, next))
            // Bản dịch vừa tới mà phim đã đi qua câu đó một chút: vẫn cho hiện một lúc, như Android.
            if lines[i].id < 0, next > position, lines[i].start > position - 8000 { end = max(end, min(position + 1500, next)) }
            if let until = late[lines[i].id] { end = max(end, min(until, next)) }
            return Cue(start: lines[i].start, end: end, text: lines[i].text)
        }
        render()
    }

    /// Chữ đã sẵn sàng liền mạch bao lâu (mili giây) kể từ chỗ đang xem.
    func ready(from place: Int64) -> Int64 {
        guard let heard else { return .max }
        var until = heard.ready(from: place)
        if translates && canTranslate && !gaveUp && !Self.isStuck(since: askedAt) && !isTranslatedByPikPak,
           let i = cues.indices.first(where: { cues[$0].end > place && cues[$0].start < until && done[ids[$0]] == nil }) {
            until = max(place, cues[i].start)
        }
        return until - place
    }

    // MARK: - Đưa câu lên hình

    /// Trình phát gọi khoảng 10 lần mỗi giây.
    func show(at time: Int64) {
        filmTime = time
        render()
    }

    /// Những câu đang hiện ở giờ `time`; `cues` xếp theo giờ bắt đầu.
    static func shown(_ cues: [Cue], at time: Int64) -> [Int] {
        // Câu cuối cùng đã bắt đầu, rồi lùi vài câu để bắt những câu chồng nhau.
        var low = 0, high = cues.count
        while low < high {
            let mid = (low + high) / 2
            if cues[mid].start <= time { low = mid + 1 } else { high = mid }
        }
        return (max(0, low - 6)..<low).filter { cues[$0].end > time }
    }

    private func render() {
        let other = secondCues.isEmpty ? "" : Self.shown(secondCues, at: filmTime - secondOffset).map { secondCues[$0].text }.joined(separator: "\n")
        if secondText != other { secondText = other }
        let time = filmTime - offset
        position = time
        guard !cues.isEmpty else {
            if !original.isEmpty { original = "" }
            if !translated.isEmpty { translated = "" }
            return
        }
        shown = Self.shown(cues, at: time)
        refreshText()
    }

    private func refreshText() {
        let source = shown.map { cues[$0].text }.joined(separator: "\n")
        // Chỉ hiện bản dịch khi đủ mọi câu đang chồng nhau, khỏi lẫn hai tiếng.
        let ready = (translates || isTranslatedByPikPak) && canTranslate && !shown.isEmpty && shown.allSatisfy { !(done[ids[$0]] ?? "").isEmpty }
        var target = ready ? shown.compactMap { done[ids[$0]] }.joined(separator: "\n") : ""
        if isTranslatedByPikPak && !target.isEmpty { PikPakTrace.shared.mark(.shown) }
        if target == source { target = "" } // máy chủ không gửi chữ gốc: khỏi hiện hai dòng giống nhau
        if original != source { original = source }
        if translated != target { translated = target }
        if !source.isEmpty { lastSeen = (source, target) }
    }

    // MARK: - Dịch

    private func startTranslating() {
        working?.cancel()
        refreshText()
        guard translates, canTranslate else {
            engine = nil
            if !translates { note = nil }
            return
        }
        note = nil
        gaveUp = false
        askedAt = nil
        guard !isTranslatedByPikPak else { return engine = nil }
        working = Task { await translateLoop() }
    }

    private func translateLoop() async {
        var failures = 0
        /// Bộ dịch không chịu cả đoạn thì gửi ít lại, để chỉ mất đúng mấy câu nó không chịu.
        var most = 50
        while !Task.isCancelled {
            let batch = Array(nextBatch().prefix(most))
            if batch.isEmpty {
                try? await Task.sleep(for: .seconds(1))
                continue
            }
            var context: [TranslateContext] = []
            for i in (0..<batch[0]).suffix(40) {
                if let text = done[ids[i]], !text.isEmpty { context.append(TranslateContext(text: line(i), done: text)) }
            }
            var lines: [String] = []
            for i in batch { lines.append(line(i)) }
            // Trong lúc chờ dịch, câu AI mới có thể chen vào giữa: nhớ mã câu, đừng nhớ thứ tự.
            let keys = batch.map { ids[$0] }
            let edition = translators.edition
            if askedAt == nil { askedAt = Date() }
            do {
                let result: (lines: [String?], engine: Translators.Engine)
                if let heard, heard.kind == .appleVi {
                    result = (try await AppleTranslate.shared.translate(lines, from: heard.language), .apple)
                } else {
                    result = try await translators.translate(
                        context: Array(context.suffix(6)), lines: lines, source: language, heard: heard != nil,
                        names: NameList.needed(names, in: lines))
                }
                guard !Task.isCancelled else { return }
                for (k, i) in keys.enumerated() {
                    if let text = result.lines[k] {
                        done[i] = text
                    } else {
                        // Mô hình bỏ sót câu này: hỏi lại hai lần rồi thôi, để tiếng gốc.
                        tries[i, default: 0] += 1
                        if tries[i, default: 0] >= 3 { done[i] = "" }
                    }
                }
                engine = result.engine
                note = nil
                gaveUp = false
                askedAt = nil
                failures = 0
                most = min(50, most * 2)
                saveCache()
                refreshText()
            } catch let error as TranslateError {
                guard !Task.isCancelled else { return }
                if error.refused {
                    askedAt = nil // bộ dịch vẫn trả lời, chỉ không chịu đoạn này
                    // Không đứng mãi ở một đoạn: nhóm nhỏ mà vẫn không chịu thì để tiếng gốc, dịch tiếp phần sau.
                    if keys.count > 10 { most = 10 } else { for i in keys { done[i] = "" } }
                    refreshText()
                    try? await Task.sleep(for: .seconds(1))
                    continue
                }
                note = error.text
                if error.exhausted || error.badKey {
                    engine = nil
                    gaveUp = true
                    // Đổi khoá hay bộ dịch thì dịch tiếp ngay; không thì mười phút hỏi lại một lần, qua ngày mới là có lượt.
                    let again = Date().addingTimeInterval(600)
                    while !Task.isCancelled, translators.edition == edition, Date() < again { try? await Task.sleep(for: .seconds(2)) }
                    continue
                }
                // Phải chờ lâu, hay anh không cho tải gói dịch của iPhone: khỏi bắt phim đứng chờ theo.
                if error.retry >= 20 || (heard?.kind == .appleVi && AppleTranslate.shared.wants == nil) { askedAt = .distantPast }
                try? await Task.sleep(for: .seconds(max(5, error.retry)))
            } catch {
                guard !Task.isCancelled else { return }
                failures += 1
                if failures >= 3 { note = "Chưa dịch được, có thể do mạng." }
                try? await Task.sleep(for: .seconds(min(60, 5 * failures)))
            }
        }
    }

    /// Đổi bảng tên: cất cho cả thư mục, rồi dịch lại những câu có tên vừa thêm, sửa hay bỏ.
    func setNames(_ new: [FixedName]) throws {
        guard new != names else { return }
        try NameList.save(new, namesKey)
        let old = Set(names), fresh = Set(new)
        names = new
        let changed = old.symmetricDifference(fresh).map(\.original)
        for i in cues.indices where changed.contains(where: { cues[i].text.localizedCaseInsensitiveContains($0) }) {
            done[ids[i]] = nil
            tries[ids[i]] = nil
        }
        saveCache()
        startTranslating()
    }

    private func line(_ i: Int) -> String { cues[i].text.replacingOccurrences(of: "\n", with: " ") }

    /// Các câu chưa dịch kể từ chỗ đang xem. Mẻ đầu nhỏ để có chữ sớm; còn xa thì gom đủ 50 câu mới gửi.
    private func nextBatch() -> [Int] {
        var found: [Int] = []
        for i in cues.indices where done[ids[i]] == nil && cues[i].end >= position - 3000 {
            if cues[i].start > position + Self.ahead { break }
            found.append(i)
            if found.count == 50 { break }
        }
        guard let first = found.first else { return [] }
        let gap = cues[first].start - position
        if gap < 20_000 { return Array(found.prefix(20)) }
        // Phụ đề AI còn đang dài thêm thì chưa gọi là hết.
        let reachesEnd = found.last == cues.count - 1 && heard?.isFinished != false
        return found.count == 50 || gap < 180_000 || reachesEnd ? found : []
    }

    // MARK: - Lưu ra file

    /// Đang có phụ đề AI, hoặc đã dịch được câu nào của file phụ đề.
    var canSave: Bool { heard != nil || (selected != nil && translates && canTranslate) }

    /// Ghi phần đã có ra thư mục phụ đề: tiếng gốc và bản dịch mỗi thứ một file. Chưa xong cả phim thì tên có "dang-do", để mở phim
    /// lần sau app không tưởng đó là phụ đề đủ.
    func saveNow(for item: PlayItem) -> String {
        guard !cues.isEmpty else { return "Chưa có câu nào để lưu" }
        let source = heard == nil ? [] : cues, isVi = heard?.isVietnamese == true
        // Câu bộ dịch không chịu dịch thì trên hình vẫn hiện lời gốc: ghi lời gốc, và tính là đã xong.
        let answered = isVi ? [] : cues.indices.filter { self.done[ids[$0]] != nil }
        let translated = answered.filter { self.done[ids[$0]]?.isEmpty == false }.count
        let done = translated == 0 ? [] : answered.map { i -> Cue in
            let text = self.done[ids[i]] ?? ""
            return Cue(start: cues[i].start, end: cues[i].end, text: text.isEmpty ? cues[i].text : text)
        }
        // PikPak có khi chỉ trả bản dịch, không có lời gốc.
        let raw = zip(source, cues.indices).contains { $0.text != self.done[ids[$1]] } ? source : []
        guard !raw.isEmpty || !done.isEmpty else { return "Chưa dịch được câu nào để lưu" }
        let isPart = heard?.isFinished == false || (!isVi && answered.count < cues.count)
        let film = MovieCode.find(item.name) ?? (item.name as NSString).deletingPathExtension
        let ear = (heard?.kind.ear ?? "phu-de").lowercased().folding(options: .diacriticInsensitive, locale: nil).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: "-")
        let start = film + (isPart ? ".dang-do." : ".") + ear
        /// Bản đủ thay cho bản dở đã lưu trước đó của chính phim này.
        func keep(_ cues: [Cue], _ tail: String) throws {
            try SavedSubtitles.keep(Data(WebSubtitles.srt(cues).utf8), name: start + tail, for: item, source: heard == nil ? selected ?? "" : "",
                                    draft: isPart ? nil : film + ".dang-do." + ear + tail)
        }
        do {
            if !raw.isEmpty { try keep(raw, isVi ? ".vi" : ".goc") }
            if !done.isEmpty { try keep(done, ".vi") }
        } catch { return "Không ghi được file: " + (errorText(error) ?? "bị ngắt") }
        return "Đã lưu " + [raw.isEmpty ? "" : "\(raw.count) câu gốc", done.isEmpty ? "" : "\(translated) câu dịch"].filter { !$0.isEmpty }.joined(separator: ", ") + " vào thư mục Phu de"
    }

    // MARK: - Nhớ bản dịch, mở lại phim khỏi tốn lượt

    private func loadCache() {
        guard language != "vi" else { return }
        let all = Data(cues.map { "\($0.start) \($0.text)" }.joined(separator: "\n").utf8)
        let name = SHA256.hash(data: all).prefix(16).map { String(format: "%02x", $0) }.joined()
        let folder = URL.cachesDirectory.appending(path: "translations")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: name + ".json")
        cacheFile = file
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([Int: String].self, from: data) {
            done = saved.filter { cues.indices.contains($0.key) }
        }
    }

    private func saveCache() {
        heard?.keep(done)
        guard let cacheFile, let data = try? JSONEncoder().encode(done.filter { !$0.value.isEmpty }) else { return }
        try? data.write(to: cacheFile, options: .atomic)
    }

    #if DEBUG
    /// Bài thử: như thể bộ dịch vừa trả các câu này, câu trống là không chịu dịch.
    func pretendTranslated(_ lines: [String]) {
        working?.cancel()
        done = [:]
        for (i, text) in zip(ids, lines) { done[i] = text }
    }
    #endif
}
