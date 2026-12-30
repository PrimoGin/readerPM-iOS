import Foundation

/// TinyASR của Telegram (Apache-2.0, dựng bằng `scripts/tinyasr.sh`): mỗi tiếng một gói khoảng 45 MB, có dấu câu, nhận được
/// danh sách tên riêng để viết cho đúng. Chuyển từ `TinyAsr.java`. Chỉ dùng trên luồng của `Hearer`.
final class TinyRecognizer {
    private let models: OpaquePointer
    private let language: String
    private let names: String

    /// `names`: tên riêng cần để ý, mỗi dòng một tên.
    init(_ pack: SpeechModel, language: String, names: String) throws {
        var why = [CChar](repeating: 0, count: 256)
        guard let made = tinyasr_load_file(pack.path("asr.tzf"), pack.path("tiny_vad.onnx"), &why, why.count) else {
            throw NasError("không mở được \(pack.name): " + String(cString: why))
        }
        tinyasr_set_threads(made, 2) // hai nhân nhanh của iPhone
        models = made
        self.language = language == "zh" ? "zh-Hans" : language
        self.names = names
    }

    deinit { tinyasr_free(models) }

    /// Nghe trọn một câu 16 kHz.
    func hear(_ sound: [Float]) -> String {
        guard let file = tinyasr_file_new(models, language, 0, nil, 0) else { return "" }
        defer { tinyasr_file_free(file) }
        if !names.isEmpty { tinyasr_file_set_context(file, names, nil, nil, 0) }
        tinyasr_file_push(file, sound, sound.count)
        tinyasr_file_finish(file)
        var rows: [String] = []
        while let row = tinyasr_file_next(file) { rows.append(String(cString: row)) }
        return Self.text(rows)
    }

    /// Các mẩu `[{"text","start","end","join"}…]` thành một dòng chữ.
    static func text(_ rows: [String]) -> String {
        var out = ""
        for row in rows {
            guard let list = try? JSONSerialization.jsonObject(with: Data(row.utf8)) as? [[String: Any]] else { continue }
            for word in list {
                if !out.isEmpty, word["join"] as? Bool != true { out += " " }
                out += word["text"] as? String ?? ""
            }
        }
        // Câu bị tách đôi có dấu ở cả hai đầu: "舞い。 .看板も" thành "舞い。看板も".
        return out.replacing(#/([。！？!?])\s*\.(?!\.)/#) { String($0.output.1) }
            .replacing(#/^[\s.。、,]+(?=[\p{L}\p{N}])/#, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Nhận ra một câu nói tiếng gì (tinylid, 4 MB, nằm sẵn trong mọi gói TinyASR).
final class TinyLanguage {
    /// Tiếng hay gặp trong phim; ít lựa chọn thì ít nhầm.
    private static let asked = "ja,vi,zh,ko,yue,en,ru,uk,fr,de,es,it,pt,th,id,hi,tr,pl,nl"
    private let model: OpaquePointer

    init(_ pack: SpeechModel) throws {
        guard let data = FileManager.default.contents(atPath: pack.path("lid.bin")),
              let made = data.withUnsafeBytes({ tinylid_load($0.bindMemory(to: UInt8.self).baseAddress, data.count) }) else {
            throw NasError("không mở được phần nhận tiếng của \(pack.name)")
        }
        model = made
    }

    deinit { tinylid_free(model) }

    func identify(_ sound: [Float]) -> (language: String, sure: Double) {
        var code = [CChar](repeating: 0, count: 32), sure: Float = 0
        guard tinylid_detect(model, sound, sound.count, Self.asked, &code, code.count, &sure) == 1 else { return ("", 0) }
        return (String(cString: code), Double(sure))
    }
}

/// Phim nói tiếng gì, từ vài câu đầu. Một câu ngắn hay bị nhận nhầm nhưng khi đó điểm tin cậy thấp; cộng vài câu lại thì đúng.
/// Cùng luật với `FilmLang.java`.
struct FilmTally {
    private var says: [String: Double] = [:]
    private var lines = 0

    var isFull: Bool { lines >= 12 }

    mutating func line(_ language: String, _ sure: Double) {
        lines += 1
        if !language.isEmpty, sure > 0 { says[language, default: 0] += sure }
    }

    /// Trống khi còn sớm quá. `now`: không còn câu nào nữa, hoặc không chờ thêm được.
    func known(_ now: Bool) -> String {
        guard let top = says.max(by: { $0.value < $1.value }), top.value >= 0.5 else { return "" } // nhạc và tiếng ồn: đoán bừa, điểm thấp
        let all = says.values.reduce(0, +)
        return now || isFull || (lines >= 3 && top.value >= 2 && top.value >= 0.7 * all) ? top.key : ""
    }
}

extension SpeechModel {
    static let tinies: [SpeechModel] = [.tinyJa, .tinyVi, .tinyZh, .tinyKo, .tinyEn]
    var isTiny: Bool { Self.tinies.contains(self) }

    /// Gói TinyASR nghe được tiếng này.
    static func tiny(for language: String) -> SpeechModel? {
        switch language {
        case "ja": return .tinyJa
        case "vi": return .tinyVi
        case "zh": return .tinyZh
        case "ko": return .tinyKo
        case "en", "ru", "uk": return .tinyEn
        default: return nil
        }
    }

    /// Gói để mở: đúng tiếng phim, chưa biết tiếng thì gói nào cũng nhận tiếng được.
    static func tinyToOpen(for language: String) -> SpeechModel {
        if let pack = tiny(for: language), pack.isReady { return pack }
        return tinies.first(where: \.isReady) ?? .tinyJa
    }

    static func tinyMissing(_ language: String) -> String {
        guard let pack = tiny(for: language) else { return "TinyASR trong app chưa có \(HeardFilm.name(of: language)), anh chọn bộ nghe khác nhé." }
        return "phim nói \(HeardFilm.name(of: language)), anh tải thêm gói \(pack.name) ở Cài đặt › Phụ đề › Mô hình nghe."
    }

    /// "Nghe tiếng Nhật, Việt": các gói đã tải.
    static var tinyNames: String {
        let had = tinies.filter(\.isReady).map { $0.name.replacingOccurrences(of: "TinyASR ", with: "") }
        return had.isEmpty ? "" : "Đã có " + had.joined(separator: "; ")
    }
}
