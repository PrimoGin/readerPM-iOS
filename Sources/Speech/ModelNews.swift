import Foundation

extension SpeechModel {
    /// Một bản của mô hình. Bản mới tải vào thư mục riêng, đủ và đúng rồi mới bỏ bản cũ, nên lúc nào cũng có cái để nghe.
    struct Edition {
        /// Số càng lớn càng mới, dùng chung với bản Android.
        let n: Int
        /// "v1.5"; trống với mô hình mới có một bản.
        let name: String
        /// Thư mục con trong thư mục của mô hình; trống là chính thư mục đó.
        let folder: String
        let note: String
        let parts: [Part]

        var transfer: Int64 { parts.reduce(0) { $0 + ($1.packed > 0 ? $1.packed : $1.size) } }
    }

    /// Bản mới nhất app này mở được: có sẵn trong app, hoặc lấy từ danh sách chung.
    var newest: Edition {
        let mine = own[0]
        guard let offer = ModelNews.offer(self), offer.n > mine.n else { return mine }
        return offer
    }

    /// Bản mới nhất đã đủ file trên máy.
    var active: Edition? {
        ([ModelNews.offer(self), ModelNews.kept(self)].compactMap { $0 } + own).sorted { $0.n > $1.n }.first(where: isWhole)
    }

    private func isWhole(_ one: Edition) -> Bool { one.parts.allSatisfy { Self.size(place(of: one).appending(path: $0.local)) == $0.size } }

    func place(of edition: Edition) -> URL { edition.folder.isEmpty ? folder : folder.appending(path: edition.folder) }
}

/// Danh sách mô hình mới, chung cho hai app: `models.json` trên release `asr-models`, bên Android ghi (`docs/MO-HINH.md`).
/// Hỏi lúc mở app khi đã cũ quá 12 giờ, và mỗi lần mở màn Mô hình nghe. Không tự tải gì: Sơn bấm Cập nhật mới tải.
enum ModelNews {
    private static let page = "https://github.com/PrimoGin/readerPM-Public-APK/releases/download/asr-models/models.json"
    static let key = "models.news"
    private static let atKey = "models.newsAt", toldKey = "models.newsTold", keptKey = "models.kept"

    enum Answer {
        case edition(SpeechModel.Edition)
        /// Bản này có file khác kiểu: app chưa biết mở.
        case needsApp(String)
        case nothing
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var read: (text: String, answers: [String: Answer])?

    static func answer(_ model: SpeechModel) -> Answer {
        let text = UserDefaults.standard.string(forKey: key) ?? ""
        return lock.withLock {
            if read?.text != text { read = (text, parse(text)) }
            return read?.answers[model.rawValue] ?? .nothing
        }
    }

    static func offer(_ model: SpeechModel) -> SpeechModel.Edition? { if case let .edition(one) = answer(model) { one } else { nil } }

    /// Tên bản mới mà app này chưa mở được.
    static func needsApp(_ model: SpeechModel) -> String? { if case let .needsApp(name) = answer(model) { name } else { nil } }

    /// Bản lấy từ danh sách đã tải về: giữ mô tả riêng, để danh sách đổi hay mất thì vẫn mở được.
    static func kept(_ model: SpeechModel) -> SpeechModel.Edition? {
        guard let text = (UserDefaults.standard.dictionary(forKey: keptKey) as? [String: String])?[model.rawValue],
              let map = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], case let .edition(one) = edition(map, for: model) else { return nil }
        return one
    }

    /// Vừa tải xong một bản: có trong danh sách thì giữ mô tả của nó.
    static func keep(_ model: SpeechModel, _ n: Int) {
        guard let map = packs(UserDefaults.standard.string(forKey: key) ?? "")[model.rawValue], (map["n"] as? NSNumber)?.intValue == n,
              let data = try? JSONSerialization.data(withJSONObject: map) else { return }
        var all = UserDefaults.standard.dictionary(forKey: keptKey) as? [String: String] ?? [:]
        all[model.rawValue] = String(decoding: data, as: UTF8.self)
        UserDefaults.standard.set(all, forKey: keptKey)
    }

    static func parse(_ text: String) -> [String: Answer] {
        let all = packs(text)
        return Dictionary(uniqueKeysWithValues: SpeechModel.allCases.compactMap { model in all[model.rawValue].map { (model.rawValue, edition($0, for: model)) } })
    }

    private static func packs(_ text: String) -> [String: [String: Any]] {
        ((try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])?["packs"] as? [String: [String: Any]]) ?? [:]
    }

    /// Mục nào sai mẫu thì bỏ cả bản đó. Tên file phải là tên trơn, để không ghi ra ngoài thư mục mô hình.
    private static func edition(_ map: [String: Any], for model: SpeechModel) -> Answer {
        func isPlain(_ name: String) -> Bool { name.wholeMatch(of: #/[A-Za-z0-9][A-Za-z0-9._-]*/#) != nil }
        guard let n = (map["n"] as? NSNumber)?.intValue, let name = map["name"] as? String, isPlain(name), let list = map["parts"] as? [[String: Any]], !list.isEmpty else { return .nothing }
        // `ios`: số bản app iPhone thấp nhất mở được, khi danh sách có ghi.
        let app = Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0
        if let least = (map["ios"] as? NSNumber)?.intValue, least > app { return n > model.own[0].n ? .needsApp(name) : .nothing }
        var parts: [SpeechModel.Part] = []
        for one in list {
            guard let asset = one["asset"] as? String, let sha = one["sha256"] as? String, let size = (one["size"] as? NSNumber)?.int64Value, size > 0,
                  isPlain(asset), sha.wholeMatch(of: #/[0-9a-f]{64}/#) != nil else { return .nothing }
            let local = one["local"] as? String ?? asset
            guard isPlain(local) else { return n > model.own[0].n ? .needsApp(name) : .nothing }
            let packed = one["gz"] as? Bool == true ? (one["transfer"] as? NSNumber)?.int64Value ?? size : 0
            parts.append(.init(asset: asset, local: local, size: size, sha: sha, packed: packed))
        }
        // Cùng tên file trong máy thì mở như cũ; thiếu hay thừa file nghĩa là kiểu khác.
        let had = Set(parts.map(\.local)), need = Set(model.own[0].parts.map(\.local))
        if !had.contains("silero_vad.onnx"), let vad = model.own[0].parts.first(where: { $0.local == "silero_vad.onnx" }) { parts.append(vad) }
        guard had.union(["silero_vad.onnx"]) == need.union(["silero_vad.onnx"]) else { return n > model.own[0].n ? .needsApp(name) : .nothing }
        return .edition(.init(n: n, name: name, folder: name, note: map["note"] as? String ?? "", parts: parts))
    }

    /// Lần hỏi được gần nhất.
    static var askedAt: Date? {
        let at = UserDefaults.standard.double(forKey: atKey)
        return at > 0 ? Date(timeIntervalSince1970: at) : nil
    }

    /// Hỏi danh sách khi đã cũ quá 12 giờ (`now`: hỏi ngay). Trả về lời báo khi có bản mới chưa từng báo.
    @MainActor static func check(now: Bool = false) async -> String? {
        let store = UserDefaults.standard, age = Date().timeIntervalSince1970 - store.double(forKey: atKey)
        if now || age > 12 * 3600 || age < 0, let url = URL(string: page) {
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
            request.setValue("readerPM", forHTTPHeaderField: "User-Agent")
            if let (data, answer) = try? await URLSession.shared.data(for: request), (answer as? HTTPURLResponse)?.statusCode == 200, data.count < 1 << 20,
               (try? JSONSerialization.jsonObject(with: data)) is [String: Any] {
                store.set(String(decoding: data, as: UTF8.self), forKey: key)
                store.set(Date().timeIntervalSince1970, forKey: atKey)
            }
        }
        SpeechModels.shared.refresh()
        let news = waiting
        guard !news.isEmpty, news != store.string(forKey: toldKey) else { return nil }
        store.set(news, forKey: toldKey)
        return "Mô hình nghe có bản mới: \(news). Vào Cài đặt › Phụ đề › Mô hình nghe để cập nhật."
    }

    /// "Haas-ja v1.5": các mô hình đã tải mà có bản mới hơn.
    @MainActor static var waiting: String {
        SpeechModel.allCases.compactMap { model in SpeechModels.shared.update(model).map { model.shortName + " " + $0.name } }.joined(separator: ", ")
    }
}

/// Phim Nhật nói qua lại nhiều: TinyASR hay viết một câu rồi bỏ phần còn lại (phim thật, Android đo 30/12: câu 8–15 giây chỉ
/// được 36% số chữ của Cohere Nano). Nên nghe thêm từng mẩu 1,2–3 giây, cắt ở chỗ nhỏ tiếng nhất, và chỉ lấy khi các mẩu có rõ
/// ràng nhiều chữ hơn; một người nói đều thì nghe cả câu đúng hơn. Chuyển từ `TalkCut.java`.
enum TalkCut {
    private static let rate = 16_000, hop = 320, wide = 960
    private static let least = rate * 6 / 5, most = rate * 3

    struct Part {
        let from: Int
        let to: Int
        let text: String
    }

    /// Mỗi mẩu bắt đầu ở đâu, cuối cùng là hết tiếng.
    static func cuts(_ sound: [Float]) -> [Int] {
        var at = [0], place = 0
        while sound.count - place > most {
            var best = place + least, low = Float.greatestFiniteMagnitude, i = place + least
            while i < place + most, i + wide <= sound.count {
                var sum: Float = 0
                for j in i..<(i + wide) { sum += sound[j] * sound[j] }
                if sum < low { (low, best) = (sum, i + wide / 2) }
                i += hop
            }
            place = best
            at.append(place)
        }
        return at + [sound.count]
    }

    static func letters(_ text: String) -> Int { text.filter { $0.isLetter || $0.isNumber }.count }

    static func isBetter(_ parts: [Part], than whole: String) -> Bool {
        let count = parts.reduce(0) { $0 + letters($1.text) }
        return count > 0 && count * 100 > letters(whole) * 115
    }

    /// Ghép mẩu thành dòng khoảng 14 chữ hoặc 4 giây. Mẩu nào mô hình cũng chấm hết câu nên dấu chấm ở đây không đáng tin;
    /// dấu hỏi và chấm than thì tin được.
    static func lines(_ parts: [Part]) -> [Part] {
        var out: [Part] = [], text = "", from = 0, to = 0
        for part in parts {
            let words = part.text.trimmingCharacters(in: .whitespacesAndNewlines).replacing(#/[。．.…、,，\s]+$/#, with: "")
            guard letters(words) > 0 else { continue }
            if text.isEmpty { from = part.from } else { text += "、" }
            text += words
            to = part.to
            if letters(text) >= 14 || to - from >= rate * 4 || words.contains(where: { "？！?!".contains($0) }) {
                out.append(Part(from: from, to: to, text: text))
                text = ""
            }
        }
        if !text.isEmpty { out.append(Part(from: from, to: to, text: text)) }
        return out
    }
}
