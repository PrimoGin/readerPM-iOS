import CryptoKit
import Foundation
import Observation

/// Mô hình nghe chạy ngay trên iPhone. File lấy từ `PrimoGin/readerPM-Public-APK`, kiểm bằng SHA-256.
/// Chuyển từ `ModelPack.java`: các mô hình nhẹ (Sơn chốt 22/12), thêm hai mô hình tiếng Nhật (23/12) và Cohere Nano (24/12).
enum SpeechModel: String, CaseIterable, Identifiable {
    case senseVoice = "sensevoice"
    case vietnamese = "vi"
    case moonshine = "moon-ja"
    case haas
    case nano
    case tinyJa = "tiny-ja"
    case tinyVi = "tiny-vi"
    case tinyZh = "tiny-zh"
    case tinyKo = "tiny-ko"
    case tinyEn = "tiny-en"
    case denoise

    struct Part {
        let asset: String
        let local: String
        let size: Int64
        let sha: String
        /// Dung lượng tải khi file được nén .gz; 0 là không nén.
        var packed: Int64 = 0
    }

    var id: String { rawValue }

    var name: String {
        switch self {
        case .senseVoice: return "SenseVoice"
        case .vietnamese: return "Zipformer tiếng Việt"
        case .moonshine: return "Moonshine tiếng Nhật"
        case .haas: return "Haas-ja (tiếng Nhật)"
        case .nano: return "Cohere Nano"
        case .tinyJa: return "TinyASR tiếng Nhật"
        case .tinyVi: return "TinyASR tiếng Việt"
        case .tinyZh: return "TinyASR tiếng Trung"
        case .tinyKo: return "TinyASR tiếng Hàn"
        case .tinyEn: return "TinyASR tiếng Anh, Nga, Ukraina"
        case .denoise: return "DPDFNet (lọc nhạc nền)"
        }
    }

    var use: String {
        switch self {
        case .senseVoice: return "Nghe tiếng Trung, Anh, Nhật, Hàn, Quảng Đông"
        case .vietnamese: return "Nghe phim nói tiếng Việt"
        case .moonshine: return "Chỉ nghe phim Nhật. Nhẹ và nhanh nhất"
        case .haas: return "Chỉ nghe phim Nhật, đúng nhất cho hội thoại"
        case .nano: return "Nghe tiếng Nhật, Hàn, Anh, Việt; phim Trung vẫn dùng SenseVoice. Ít bịa chữ nhất, nhưng nặng: lúc nghe tốn khoảng 1,5 GB RAM"
        case .tinyJa: return "Nghe phim Nhật. Nhẹ, tự nhận ra tiếng phim. Hội thoại dày thì sót chữ hơn Haas-ja và Cohere Nano"
        case .tinyVi: return "Nghe phim nói tiếng Việt. Có viết hoa và dấu câu"
        case .tinyZh, .tinyKo, .tinyEn: return "Nhẹ, có dấu câu, tự nhận ra tiếng phim"
        case .denoise: return "Lọc nhạc và tiếng ồn khỏi lời nói trước khi nghe"
        }
    }

    private static let silero = Part(asset: "silero_vad.onnx", local: "silero_vad.onnx", size: 643_854,
                                     sha: "9e2449e1087496d8d4caba907f23e0bd3f78d91fa552479bb9c23ac09cbb1fd6")

    private static func tiny(_ asset: String, _ size: Int64, _ packed: Int64, _ sha: String) -> [Part] {
        [silero,
         Part(asset: "tinyasr-silero_vad.onnx.gz", local: "tiny_vad.onnx", size: 2_204_103,
              sha: "f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31", packed: 1_936_861),
         Part(asset: "tinyasr-lid.bin.gz", local: "lid.bin", size: 4_443_098,
              sha: "fd4535843d26625a3267b5ca269e145007c62188da718672930bb409653e64bc", packed: 3_878_012),
         Part(asset: "tinyasr-\(asset).tzf.gz", local: "asr.tzf", size: size, sha: sha, packed: packed)]
    }

    /// Haas-ja v1.0, tới Bản 23: máy nào đã tải thì dùng tiếp tới khi cập nhật.
    private static let firstHaas = [
        silero,
        Part(asset: "haas-ja-tokens.txt", local: "tokens.txt", size: 28_704,
             sha: "ec78b13c5d9f156cf0d5fdbd6b5aec5785680f319c92630c11d5d11b14b83a84"),
        Part(asset: "haas-ja-decoder.int8.onnx", local: "decoder.int8.onnx", size: 3_999_407,
             sha: "908f927904f173b887df5c8b856a0111b813371f92971084ec8bc1eaff996dfa"),
        Part(asset: "haas-ja-joiner.int8.onnx", local: "joiner.int8.onnx", size: 3_057_993,
             sha: "bbd7583a0cad71cc5314d2076057cf7a36de62f9298f708211d9584a6dbbf196"),
        Part(asset: "haas-ja-encoder.int8.onnx", local: "encoder.int8.onnx", size: 652_283_116,
             sha: "3c9223f05eb8fb24901709c8b56cfe56459fa01f6702c824085ca16fd979e16f"),
    ]

    /// Các bản app biết sẵn, mới nhất đứng đầu.
    var own: [Edition] {
        guard self == .haas else { return [Edition(n: 1, name: "", folder: "", note: "", parts: first)] }
        return [Edition(n: 2, name: "v1.5", folder: "v1.5", note: "nghe hội thoại đúng hơn, nhẹ hơn, bỏ tiếng ậm ừ", parts: first),
                Edition(n: 1, name: "v1.0", folder: "", note: "", parts: Self.firstHaas)]
    }

    /// File của bản đang dùng; chưa tải thì của bản sẽ tải.
    var parts: [Part] { (active ?? newest).parts }

    private var first: [Part] {
        switch self {
        case .senseVoice:
            return [
                Self.silero,
                Part(asset: "sensevoice-tokens.txt", local: "tokens.txt", size: 315_894,
                     sha: "f449eb28dc567533d7fa59be34e2abca8784f771850c78a47fb731a31429a1dc"),
                Part(asset: "sensevoice-int8-2024-07-17.onnx.gz", local: "model.int8.onnx", size: 239_233_841,
                     sha: "c71f0ce00bec95b07744e116345e33d8cbbe08cef896382cf907bf4b51a2cd51", packed: 160_205_860),
            ]
        case .vietnamese:
            return [
                Self.silero,
                Part(asset: "vi-zipformer-tokens.txt", local: "tokens.txt", size: 25_847,
                     sha: "f536d03c2e95ebd2930cf0abec88e823bd17d3c1933da7ae6a82db3b80605e15"),
                Part(asset: "vi-zipformer-decoder.onnx", local: "decoder.onnx", size: 5_165_084,
                     sha: "d1d27cca84c824a8acf5ce6edf0f2c0880cfe295d2e69b95134de1707e1d9998"),
                Part(asset: "vi-zipformer-joiner.int8.onnx", local: "joiner.int8.onnx", size: 1_033_417,
                     sha: "38ec49e1c18e4feb0cad4de13e25c83a866cf56f4a66f22e8ff579d591a69a46"),
                Part(asset: "vi-zipformer-encoder.int8.onnx", local: "encoder.int8.onnx", size: 70_876_129,
                     sha: "b3abdef7a660fea7faf5e076b3c7613b0fc98406707103784d018189bb522124"),
            ]
        case .moonshine:
            return [
                Self.silero,
                Part(asset: "moonshine-ja-tokens.txt", local: "tokens.txt", size: 549_350,
                     sha: "2870d843e14c1e187bf1913a521562a63b53933814bd7f2145120468f494a049"),
                Part(asset: "moonshine-ja-encoder_model.ort", local: "encoder_model.ort", size: 13_238_184,
                     sha: "86ece73812604b9b5f1274b4d1e6eec0d783b96088ff46d49e30a53f881cad73"),
                Part(asset: "moonshine-ja-decoder_model_merged.ort", local: "decoder_model_merged.ort", size: 58_327_272,
                     sha: "9fcd9b71323a496b307e20dd305c4e9a1b533c7bedd6e4f660e974967dd60bb6"),
            ]
        case .haas:
            // Bản 4 bit của sherpa-onnx, bộ giải mã nối sẵn kiểu bỏ tiếng ậm ừ (`tools/wrap_haas_ja.py`, repo readerPM).
            // Encoder gọi file .weights theo tên: hai file phải nằm cạnh nhau, giữ đúng tên.
            return [
                Self.silero,
                Part(asset: "haas-ja-tokens.txt", local: "tokens.txt", size: 28_704,
                     sha: "ec78b13c5d9f156cf0d5fdbd6b5aec5785680f319c92630c11d5d11b14b83a84"),
                Part(asset: "haas-ja-v1.5-decoder.int8.onnx", local: "decoder.int8.onnx", size: 4_001_073,
                     sha: "89fcd645b0f276f909878d78ee4bcdad1c8dba6b28a8ae3c4deecec68f78b150"),
                Part(asset: "haas-ja-v1.5-joiner.int8.onnx", local: "joiner.int8.onnx", size: 3_057_993,
                     sha: "7c0b79d8e7191984aef2e41e30fd53e3e36c398ce8e9fbbbd621e11063064b2b"),
                Part(asset: "haas-ja-v1.5-encoder.int4.onnx.gz", local: "encoder.int4.onnx", size: 41_939_117,
                     sha: "988723e640db6731a6b362b2605018cd60b847c656a521c93f0ff47859b462ff", packed: 37_347_118),
                Part(asset: "haas-ja-v1.5-encoder.int4.weights.gz", local: "encoder.int4.weights", size: 346_660_864,
                     sha: "e2a15518a27915f00ad4d2ebbe1e179275e9687d150af751232871ed2cced000", packed: 290_280_557),
            ]
        case .nano:
            // Bản int8 của sherpa-onnx, bọc lại bằng `tools/wrap_cohere_nano.py` (repo readerPM) cho bản 2.0.4 đọc được.
            return [
                Self.silero,
                Part(asset: "cohere-nano-tokens.txt", local: "tokens.txt", size: 207_432,
                     sha: "21ab6cd6f8e45f78021764f2e904e66434ff3a82508463a7f0a218eada320899"),
                Part(asset: "cohere-nano-decoder.int8.onnx.gz", local: "decoder.int8.onnx", size: 199_824_695,
                     sha: "002d10a92376fc06bd10a83974fc464349eea85f693912be4432ba4f01f1ffd9", packed: 118_440_933),
                Part(asset: "cohere-nano-encoder.int8.onnx.gz", local: "encoder.int8.onnx", size: 754_558_800,
                     sha: "178e6ab1e93f4e3f19fcaef52d7051c18fa948ada3546018881d6beee968d04a", packed: 459_792_482),
            ]
        case .tinyJa: return Self.tiny("ja", 43_302_166, 38_764_152, "a26b9d0a81371d26fd8bb53feff6488051496d9843da86a74f5838dc560b6da8")
        case .tinyVi: return Self.tiny("vi", 41_179_177, 36_794_081, "6c4f2ad58ad6444bae8c636c98d0ed6ef8305f266bac5769d948dcb366ade31f")
        case .tinyZh: return Self.tiny("zh", 49_852_403, 37_248_441, "77e634e6b16298862169df056b9f279dc9d4fd13f982eccc4f690c86a35e1bdd")
        case .tinyKo: return Self.tiny("ko", 42_241_406, 37_771_646, "e35c44fd5da9f41daed7a7a2f18ef5cf3c00946a828de698258a28dce367dc4b")
        case .tinyEn: return Self.tiny("en-ru-uk", 38_257_705, 33_400_935, "78ab8bfdf294829dcc804ec9403283bb9ce4e69483ea59812c49ea5934b7ee69")
        case .denoise:
            return [Part(asset: "dpdfnet2.onnx", local: "dpdfnet2.onnx", size: 10_249_356,
                         sha: "ce35d6025fc71df0ef10d1540e1b7916837bbfe5f6896deb744508d2cad487a9")]
        }
    }

    /// RAM còn trống cần có trước khi mở, để iOS không tắt app giữa chừng.
    var memory: Int { self == .nano ? 1_900 << 20 : self == .haas ? ((active?.n ?? 2) >= 2 ? 1_000 : 1_400) << 20 : 0 }

    var transfer: Int64 { newest.transfer }

    /// Tên không kèm phần trong ngoặc.
    var shortName: String { name.replacing(#/\s*\(.*/#, with: "") }

    /// Tên kèm bản: "Haas-ja v1.5".
    func title(_ edition: Edition) -> String { edition.name.isEmpty ? shortName : shortName + " " + edition.name }

    static let home = URL.applicationSupportDirectory.appending(path: "models")
    var folder: URL { Self.home.appending(path: rawValue) }

    func path(_ local: String) -> String { place(of: active ?? newest).appending(path: local).path }

    /// Có bản nào đủ file chưa; từng file đã qua SHA-256 lúc tải về.
    var isReady: Bool { active != nil }

    static func size(_ file: URL) -> Int64 {
        ((try? FileManager.default.attributesOfItem(atPath: file.path)[.size]) as? NSNumber)?.int64Value ?? -1
    }
}

/// Tải, kiểm và xoá mô hình.
@MainActor
@Observable
final class SpeechModels {
    static let shared = SpeechModels()

    enum State: Equatable {
        case missing
        case loading(Double)
        case checking
        case ready
        case failed(String)
    }

    private(set) var states: [SpeechModel: State] = [:]
    /// Bản đang dùng được trên máy, kể cả lúc đang tải bản mới hơn.
    private(set) var editions: [SpeechModel: SpeechModel.Edition] = [:]
    @ObservationIgnored private var tasks: [SpeechModel: Task<Void, Never>] = [:]

    private static let release = "https://github.com/PrimoGin/readerPM-Public-APK/releases/download/asr-models/"

    init() { refresh() }

    /// Xem lại trên máy có gì; gọi khi vừa đọc danh sách bản mới.
    func refresh() {
        for model in SpeechModel.allCases where tasks[model] == nil {
            editions[model] = model.active
            if case .failed = state(model), editions[model] == nil { continue }
            states[model] = editions[model] == nil ? .missing : .ready
        }
    }

    /// Bản mới hơn bản đang dùng, chưa tải.
    func update(_ model: SpeechModel) -> SpeechModel.Edition? {
        guard let now = editions[model] else { return nil }
        let new = model.newest
        return new.n > now.n ? new : nil
    }

    func state(_ model: SpeechModel) -> State { states[model] ?? .missing }
    func isReady(_ model: SpeechModel) -> Bool { editions[model] != nil }

    func download(_ model: SpeechModel) {
        guard tasks[model] == nil, !isReady(model) || update(model) != nil else { return }
        states[model] = .loading(0)
        ScreenAwake.set(.models, true)
        tasks[model] = Task {
            do {
                try await fetch(model)
                states[model] = .ready
            } catch {
                states[model] = errorText(error).map { .failed($0) } ?? (isReady(model) ? .ready : .missing)
            }
            editions[model] = model.active
            tasks[model] = nil
            ScreenAwake.set(.models, !tasks.isEmpty)
        }
    }

    func cancel(_ model: SpeechModel) { tasks[model]?.cancel() }

    func remove(_ model: SpeechModel) {
        cancel(model)
        try? FileManager.default.removeItem(at: model.folder)
        editions[model] = nil
        states[model] = .missing
    }

    private func fetch(_ model: SpeechModel) async throws {
        let files = FileManager.default, edition = model.newest, place = model.place(of: edition)
        try files.createDirectory(at: place, withIntermediateDirectories: true)
        // Tải lại được lúc nào cũng được, không cần vào bản sao lưu iCloud.
        var home = SpeechModel.home
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? home.setResourceValues(values)

        let missing = edition.parts.filter { SpeechModel.size(place.appending(path: $0.local)) != $0.size }
        try FileDownload.checkSpace(missing.reduce(0) { $0 + $1.size + $1.packed })
        let total = Double(edition.transfer)
        var before = total - Double(missing.reduce(0) { $0 + ($1.packed > 0 ? $1.packed : $1.size) })
        for part in missing {
            guard let url = URL(string: Self.release + part.asset) else { throw URLError(.badURL) }
            let work = place.appending(path: part.asset + ".tai")
            try files.createDirectory(at: work, withIntermediateDirectories: true)
            let meter = DownloadMeter()
            let had = before
            let ticker = Task {
                while !Task.isCancelled {
                    if case .loading = states[model] { states[model] = .loading(min(1, (had + Double(meter.now.bytes)) / total)) }
                    try? await Task.sleep(for: .milliseconds(400))
                }
            }
            defer { ticker.cancel() }
            let got = try await FileDownload.run(url, headers: ["User-Agent": "readerPM"], folder: work, meter: meter, anything: true).file
            ticker.cancel()
            states[model] = .checking
            let target = place.appending(path: part.local)
            do { try await Self.unpack(got, part, to: target) } catch {
                try? files.removeItem(at: work)
                throw error
            }
            try? files.removeItem(at: work)
            before += Double(part.packed > 0 ? part.packed : part.size)
            states[model] = .loading(before / total)
        }
        ModelNews.keep(model, edition.n)
        // Đủ và đúng rồi mới bỏ bản cũ. Phim đang nghe bằng bản cũ vẫn chạy: file đang mở thì iOS giữ tới lúc đóng.
        guard !edition.folder.isEmpty, model.active?.n == edition.n else { return }
        for old in (try? files.contentsOfDirectory(at: model.folder, includingPropertiesForKeys: nil)) ?? [] where old.lastPathComponent != edition.folder { try? files.removeItem(at: old) }
    }

    /// Giải nén, kiểm SHA-256 rồi mới đặt vào chỗ. Chạy ngoài luồng chính.
    private nonisolated static func unpack(_ got: URL, _ part: SpeechModel.Part, to target: URL) async throws {
        try await Task.detached {
            let files = FileManager.default
            var ready = got
            if part.packed > 0 {
                ready = got.deletingLastPathComponent().appending(path: "ruot")
                guard rpm_gunzip(got.path, ready.path) == 0 else { throw NasError("Mô hình tải về bị hỏng, anh tải lại nhé.") }
            }
            var sum = SHA256()
            let file = try FileHandle(forReadingFrom: ready)
            defer { try? file.close() }
            while let piece = try file.read(upToCount: 4 << 20), !piece.isEmpty { sum.update(data: piece) }
            guard sum.finalize().map({ String(format: "%02x", $0) }).joined() == part.sha else {
                throw NasError("Mô hình tải về bị hỏng, anh tải lại nhé.")
            }
            try? files.removeItem(at: target)
            try files.moveItem(at: ready, to: target)
        }.value
    }
}

/// Phim nghe bằng mô hình nào, và chốt chặn cho mô hình nặng: iOS tắt app vì thiếu RAM thì không báo gì, nên app
/// tự đánh dấu lúc đang dùng; mở lại mà dấu còn đó thì quay về SenseVoice.
@MainActor
enum PickedEar {
    private static let key = "ai.ja", mark = "ai.heavy"

    static var kind: HeardFilm.Kind {
        get { UserDefaults.standard.string(forKey: key).flatMap { HeardFilm.Kind(rawValue: $0) }.flatMap { all.contains($0) ? $0 : nil } ?? .foreign }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }

    static let all: [HeardFilm.Kind] = [.foreign, .tiny, .apple, .nano, .haas, .moonshine]

    /// Chưa biết phim nói tiếng gì thì bắt đầu bằng bộ nào. TinyASR tự nhận ra tiếng; bộ nghe của iPhone thì không, nên
    /// có SenseVoice vẫn để SenseVoice nhận trước.
    static var first: HeardFilm.Kind {
        // Anh chọn hẳn bộ chỉ nghe tiếng Nhật thì nghe luôn, khỏi chờ nhận tiếng và không cần SenseVoice.
        if kind.isJapanese, kind.isReady { return kind }
        if kind == .tiny, kind.isReady { return .tiny }
        if kind == .apple, kind.isReady, !HeardFilm.Kind.foreign.isReady { return .apple }
        return .foreign
    }

    /// Bộ nghe đã chọn, nếu nghe được tiếng này và đã tải; không thì SenseVoice.
    static func best(for language: String) -> HeardFilm.Kind {
        kind.hears(language) && kind.isReady ? kind : .foreign
    }

    /// Phim nói tiếng Việt thì nghe bằng bộ nào.
    static var vietnamese: HeardFilm.Kind {
        let one = best(for: "vi")
        return one == .nano || one == .tiny || (one == .apple && !HeardFilm.Kind.vietnamese.isReady) ? one : .vietnamese
    }

    private(set) static var isHeavy = false

    static func heavy(_ on: Bool) {
        isHeavy = on
        UserDefaults.standard.set(on, forKey: mark)
    }

    /// Ra nền thì iOS được quyền tắt app, không tính là thiếu RAM.
    static func inBackground(_ out: Bool) { if isHeavy { UserDefaults.standard.set(!out, forKey: mark) } }

    /// Gọi một lần lúc mở app; trả về lời báo nếu lần trước app bị tắt giữa chừng.
    static func recover() -> String? {
        guard UserDefaults.standard.bool(forKey: mark) else { return nil }
        UserDefaults.standard.set(false, forKey: mark)
        let name = kind.isHeavy ? kind.ear : "mô hình nặng"
        kind = .foreign
        return "Lần trước app bị tắt lúc đang nghe bằng \(name), có thể vì thiếu RAM. App tạm quay về SenseVoice. Muốn thử lại thì chọn lại trong bảng Phụ đề."
    }
}
