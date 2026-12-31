import Foundation

/// Dịch bằng Gemini trên khoá AI Studio của Sơn, dùng lần lượt các mô hình miễn phí. Chuyển từ `Gemini.java`.
actor GeminiClient {
    static let keyName = "gemini.key"
    private static let zone = "America/Los_Angeles" // Google tính ngày theo giờ này

    /// Mô hình miễn phí: lần mỗi phút, lần mỗi ngày (số AI Studio hiện cho khoá của Sơn). Xếp theo lần gọi thật
    /// 24/12/2026 bên bản Android: hay và trả lời nhanh đứng trước. Bản mạnh chỉ có 20 lần một ngày nên để dành cho
    /// đoạn dài, xem `pick`. Thêm mô hình thì tăng `planVersion`.
    private static let plan: [(name: String, perMinute: Int, perDay: Int)] = [
        ("4 hydrogen", 5, 20),
        ("3 flash", 5, 20),
        ("helium", 5, 20),
        ("3 8 flash", 5, 20),
        ("3 1 flash lite", 15, 500),
        ("3 5 flash lite", 15, 500),
        ("gemma 4 31b", 30, 14_400),
        ("gemma 4 26b", 30, 14_400),
        ("3 6 flash", 5, 20),
    ]
    private static let planVersion = 2
    /// Gemma chỉ nhận 16.000 token mỗi phút; ít hơn một chút cho chắc.
    private static let gemmaTokens = 14_000.0
    /// Đổi mô hình tối đa bấy nhiêu lần cho một đoạn.
    private static let mostMoves = 4

    struct Model: Codable {
        let id: String
        let label: String
        let perMinute: Int
        let perDay: Int

        var isGemma: Bool { id.lowercased().contains("gemma") }
        /// Thứ tự cho đoạn ngắn: Lite, bản mạnh, rồi Gemma vì mỗi lần mất 20 tới 60 giây.
        var small: Int { id.lowercased().contains("lite") ? 0 : isGemma ? 2 : 1 }
    }

    struct Usage: Codable {
        var day = ""
        var calls: [String: Int] = [:]
        var out: Set<String> = []

        func left(_ model: Model) -> Bool { !out.contains(model.id) && calls[model.id, default: 0] < model.perDay }
    }

    /// Mỗi mô hình có nhịp gọi riêng.
    private var nextCall: [String: Date] = [:]
    /// Mô hình vừa quá tải hoặc không chịu dịch: để yên tới lúc này.
    private var resting: [String: Date] = [:]
    /// Mô hình không nhận mục "thinking".
    private var plainModels: Set<String> = []
    /// Mô hình không nhận khuôn JSON.
    private var looseModels: Set<String> = []
    private var checkedPlan = false

    private let api: String
    private let store: UserDefaults
    private let readKey: @Sendable () -> String?
    /// Chờ một mô hình trả lời bao lâu; Gemma chậm hơn hẳn nên có mức riêng.
    private let patience: Double, gemmaPatience: Double

    /// Các tham số chỉ để bài thử đưa vào máy chủ giả.
    init(api: String = "https://generativelanguage.googleapis.com/v1beta/", store: UserDefaults = .standard,
         patience: Double = 40, gemmaPatience: Double = 90,
         key: @escaping @Sendable () -> String? = { Keychain.string(GeminiClient.keyName) }) {
        self.api = api
        self.store = store
        self.patience = patience
        self.gemmaPatience = gemmaPatience
        readKey = key
    }

    // MARK: Chuỗi mô hình và số lượt hôm nay

    private var chain: [Model] {
        store.data(forKey: "gemini.chain")
            .flatMap { try? JSONDecoder().decode([Model].self, from: $0) }
            .map(Self.ranked) ?? []
    }

    /// Chuỗi do bản cũ lưu còn theo thứ tự cũ.
    static func ranked(_ models: [Model]) -> [Model] {
        func rank(_ m: Model) -> Int {
            let id = core(m.id), shown = shownCore(m.label)
            return plan.firstIndex { $0.name == id || $0.name == shown } ?? plan.count
        }
        return models.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
    }

    /// Đoạn trên 20 câu dùng bản mạnh trước; đoạn ngắn (đang cần gấp, hoặc vài câu lẻ) dùng bản Lite, vừa nhanh vừa
    /// không phí lượt của bản mạnh.
    static func pick(_ models: [Model], lines: Int, usage: Usage, resting: [String: Date], now: Date = Date()) -> Model? {
        let left = models.filter { usage.left($0) }
        let awake = left.filter { (resting[$0.id] ?? .distantPast) <= now }
        // Mọi mô hình đều đang nghỉ: lấy cái sắp nghỉ xong nhất.
        if awake.isEmpty { return left.min { (resting[$0.id] ?? now) < (resting[$1.id] ?? now) } }
        if lines > 20 { return awake.first }
        let least = awake.map(\.small).min()
        return awake.first { $0.small == least }
    }

    private var usage: Usage {
        get {
            let saved = store.data(forKey: "gemini.usage")
                .flatMap { try? JSONDecoder().decode(Usage.self, from: $0) }
            let today = TranslateFormat.day(Self.zone)
            if let saved, saved.day == today { return saved }
            return Usage(day: today)
        }
        set { store.set(try? JSONEncoder().encode(newValue), forKey: "gemini.usage") }
    }

    /// Lượt gọi hôm nay của từng mô hình, để hiện trong Cài đặt.
    var today: [(name: String, used: Int, most: Int, isOut: Bool)] {
        let used = usage
        return chain.map { ($0.label, used.calls[$0.id, default: 0], $0.perDay, !used.left($0)) }
    }

    var isOut: Bool {
        let all = chain, used = usage
        return !all.isEmpty && !all.contains { used.left($0) }
    }

    func keyChanged() {
        store.removeObject(forKey: "gemini.chain")
        store.removeObject(forKey: "gemini.usage")
    }

    /// "gemini-3.5-flash-lite-preview-09-2025" thành "3 5 flash lite".
    static func core(_ name: String) -> String {
        var n = name.lowercased()
        if n.hasPrefix("models/") { n = String(n.dropFirst(7)) }
        var words = n.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.map(String.init)
        // "gemma-4-26b-a4b-it" thành "gemma 4 26b"
        if words.first == "gemma" { return words.prefix(3).joined(separator: " ") }
        guard words.first == "gemini" else { return "" }
        words.removeFirst()
        let release: Set<String> = ["preview", "latest", "exp", "experimental", "stable"]
        while words.count > 1, let last = words.last,
              release.contains(last) || ((2...4).contains(last.count) && last.allSatisfy(\.isNumber)) {
            words.removeLast()
        }
        return words.joined(separator: " ")
    }

    /// Như `core`, cho tên để hiện: có khi Google bỏ chữ "Gemini" ở đầu.
    private static func shownCore(_ label: String) -> String {
        let low = label.lowercased()
        return core(low.hasPrefix("gemini") || low.hasPrefix("gemma") ? low : "gemini " + low)
    }

    /// Hỏi Google khoá này dùng được mô hình nào rồi xếp theo `plan`. Trả về tên để hiện.
    func findModels() async throws -> String {
        guard let key = readKey() else {
            throw TranslateError(text: "Chưa có khoá Gemini", badKey: true)
        }
        var all: [JSONMap] = []
        var page = ""
        for _ in 0..<10 {
            let address = api + "models?pageSize=1000" + (page.isEmpty ? "" : "&pageToken=" + NasPath.escape(page))
            var request = URLRequest(url: URL(string: address)!)
            request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
            let json = try await send(request, within: 40)
            all += json.list("models")
            page = json.text("nextPageToken")
            if page.isEmpty { break }
        }
        var found: [Model] = []
        for want in Self.plan {
            let fits = all.filter { m in
                let id = m.text("name").lowercased()
                guard !["tts", "image", "audio", "live", "embedding"].contains(where: { id.contains($0) }),
                      (m["supportedGenerationMethods"] as? [String])?.contains("generateContent") == true else {
                    return false
                }
                return Self.core(id) == want.name || Self.shownCore(m.text("displayName")) == want.name
            }
            func isPreview(_ m: JSONMap) -> Bool {
                let id = m.text("name").lowercased()
                return id.contains("preview") || id.contains("exp")
            }
            guard let best = fits.first(where: { !isPreview($0) }) ?? fits.first else { continue }
            let name = best.text("name")
            let id = name.hasPrefix("models/") ? String(name.dropFirst(7)) : name
            let shown = best.text("displayName")
            found.append(Model(id: id, label: shown.isEmpty ? id : shown,
                               perMinute: want.perMinute, perDay: want.perDay))
        }
        if found.isEmpty { throw TranslateError(text: "Khoá này không dùng được mô hình Gemini nào trong danh sách") }
        store.set(try JSONEncoder().encode(found), forKey: "gemini.chain")
        store.set(Self.planVersion, forKey: "gemini.plan")
        return found.map(\.label).joined(separator: " → ")
    }

    // MARK: Dịch

    func translate(context: [TranslateContext], lines: [String], source: String, heard: Bool, names: [FixedName] = []) async throws -> [String?] {
        guard let key = readKey() else {
            throw TranslateError(text: "Chưa có khoá Gemini", badKey: true)
        }
        if chain.isEmpty {
            _ = try await findModels()
        } else if store.integer(forKey: "gemini.plan") != Self.planVersion, !checkedPlan {
            // App vừa có thêm mô hình: hỏi lại danh sách một lần; không hỏi được thì dùng tạm danh sách cũ.
            checkedPlan = true
            _ = try? await findModels()
        }
        let input = try TranslateFormat.input(context: context, lines: lines)
        let system = TranslateFormat.system(source: source, heard: heard, fixed: names)
        var lookedAgain = false
        var moves = 0
        denied = denied.filter { $0.value.until > Date() }
        /// Bản dịch thiếu nhiều câu nhưng đỡ hơn không có gì.
        var partial: [String?]?
        while true {
            let open = chain.filter { denied[$0.id] == nil }
            // Mô hình nào cũng bị từ chối thì đúng là khoá hỏng. Bấm dịch lại thì thử lại từ đầu.
            if open.isEmpty, let error = denied.values.first?.error {
                denied = [:]
                throw error
            }
            guard let model = Self.pick(open, lines: lines.count, usage: usage, resting: resting) else {
                if let partial { return partial }
                throw TranslateError(text: "Đã hết lượt gọi Gemini hôm nay", exhausted: true)
            }
            try await takeTurn(model, tokens: TranslateFormat.tokens(system + input))
            do {
                let reply = try await ask(model, key: key, system: system, input: input)
                let out = try TranslateFormat.parse(reply, count: lines.count)
                func got(_ lines: [String?]) -> Int { lines.reduce(0) { $0 + (($1 ?? "").isEmpty ? 0 : 1) } }
                if got(out) * 2 >= lines.count { return out }
                if got(out) > got(partial ?? []) { partial = out }
                throw TranslateError(text: "Gemini dịch thiếu câu", retry: 5, rest: 600, refused: true)
            } catch let error as TranslateError where error.isModel {
                denied[model.id] = (error, Date().addingTimeInterval(3600))
            } catch let error as TranslateError where error.exhausted {
                usage.out.insert(model.id) // hết lượt mô hình này, sang mô hình sau
            } catch let error as TranslateError where !error.badKey {
                // Quá tải, quá chậm, gọi dồn hoặc không chịu dịch đoạn này: mô hình khác dịch thay.
                resting[model.id] = Date().addingTimeInterval(max(error.rest, error.retry))
                moves += 1
                if moves > Self.mostMoves {
                    if let partial { return partial }
                    throw error
                }
            } catch is ModelGone {
                usage.out.insert(model.id)
                if !lookedAgain {
                    lookedAgain = true
                    _ = try await findModels()
                }
            }
        }
    }

    private struct ModelGone: Error {}

    /// Mô hình Google không cho khoá này dùng, và nghỉ hỏi tới lúc nào.
    private var denied: [String: (error: TranslateError, until: Date)] = [:]

    private func takeTurn(_ model: Model, tokens: Int) async throws {
        let start = max(Date(), nextCall[model.id] ?? .distantPast)
        var gap = 60 / Double(model.perMinute) + 0.3
        if model.isGemma { gap = max(gap, Double(tokens) * 60 / Self.gemmaTokens) }
        nextCall[model.id] = start.addingTimeInterval(gap)
        let wait = start.timeIntervalSinceNow
        if wait > 0 { try await Task.sleep(for: .seconds(wait)) }
    }

    private func ask(_ model: Model, key: String, system: String, input: String) async throws -> String {
        while true {
            let thinking = plainModels.contains(model.id) ? nil : Self.thinking(model.id)
            do {
                return try await post(model, key: key, system: system, input: input, thinking: thinking)
            } catch let error as TranslateError where !error.isServer && !error.refused {
                // Mô hình không nhận phần nào thì bỏ đúng phần đó, gửi lại, và nhớ cho lần sau.
                let why = error.text.lowercased()
                if thinking != nil && why.contains("thinking") {
                    plainModels.insert(model.id)
                } else if !looseModels.contains(model.id) && ["schema", "json mode", "mime"].contains(where: { why.contains($0) }) {
                    looseModels.insert(model.id)
                } else { throw error }
            }
        }
    }

    /// Dịch phụ đề không cần "suy nghĩ": tắt ở đời 2.x, mức thấp nhất từ đời 3 trở đi. Từ 3.8 không còn mức "minimal".
    static func thinking(_ id: String) -> JSONMap? {
        let m = id.lowercased()
        if m.contains("gemini-2.") { return ["thinkingBudget": 0] }
        if m.contains("gemma-4") || m.contains("helium") { return ["thinkingLevel": "minimal"] }
        if let found = m.firstMatch(of: #/gemini-(\d+)(?:\.(\d+))?/#), let major = Int(found.1), major >= 3 {
            let minor = found.2.flatMap { Int($0) } ?? 0
            return ["thinkingLevel": major == 3 && minor < 8 ? "minimal" : "low"]
        }
        return nil
    }

    private func post(_ model: Model, key: String, system: String, input: String,
                      thinking: JSONMap?) async throws -> String {
        let item: JSONMap = [
            "type": "OBJECT",
            "properties": ["i": ["type": "INTEGER"], "t": ["type": "STRING"]],
            "required": ["i", "t"],
        ]
        var generation: JSONMap = ["temperature": 0.15]
        if !looseModels.contains(model.id) {
            generation["responseMimeType"] = "application/json"
            generation["responseSchema"] = ["type": "ARRAY", "items": item] as JSONMap
        }
        if let thinking { generation["thinkingConfig"] = thinking }
        let body: JSONMap = [
            "systemInstruction": ["parts": [["text": system]]],
            "contents": [["role": "user", "parts": [["text": input]]] as JSONMap],
            "generationConfig": generation,
        ]
        guard let url = URL(string: api + "models/" + model.id + ":generateContent") else { throw ModelGone() }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        usage.calls[model.id, default: 0] += 1
        let reply: JSONMap
        do { reply = try await send(request, within: model.isGemma ? gemmaPatience : patience) } catch {
            // Mất mạng thì chưa gửi được gì; máy chủ hỏng hay không có mô hình này cũng không mất lượt.
            if error is URLError || error is ModelGone || (error as? TranslateError)?.isServer == true { usage.calls[model.id, default: 1] -= 1 }
            throw error
        }
        let first = reply.list("candidates").first
        let text = (first?.object("content")?.list("parts") ?? [])
            .filter { !$0.flag("thought") }.map { $0.text("text") }.joined()
        if text.isEmpty {
            let why = first?.text("finishReason") ?? ""
            throw TranslateError(text: "Gemini không trả bản dịch" + (why.isEmpty ? "" : " (\(why))"),
                                 retry: 5, rest: 600, refused: true)
        }
        return text
    }

    private func send(_ request: URLRequest, within seconds: Double) async throws -> JSONMap {
        let (data, response) = try await TranslateFormat.data(for: request, within: seconds)
        let http = response as? HTTPURLResponse
        let status = http?.statusCode ?? 0
        if (200..<300).contains(status) {
            guard let json = (try? JSONSerialization.jsonObject(with: data)) as? JSONMap else {
                throw TranslateError(text: "Gemini trả dữ liệu lạ")
            }
            return json
        }
        if status == 404 { throw ModelGone() }

        let (message, code, lower) = TranslateFormat.errorMessage(data)
        let tail = message.isEmpty ? "" : ": " + message
        if status == 400 && (lower.contains("api key not valid") || lower.contains("api_key_invalid")) {
            throw TranslateError(text: "Khoá Gemini không đúng", badKey: true)
        }
        if status == 401 || status == 403 {
            // 403 có khi chỉ là khoá này không được dùng riêng mô hình đó.
            let isKey = status == 401 || !request.url!.path.contains(":generateContent")
                || ["api key", "api_key", "suspended", "service_disabled", "has not been used", "unregistered caller", "consumer"].contains { lower.contains($0) }
            throw TranslateError(text: "Google từ chối khoá Gemini (\(status))" + tail, badKey: true, isModel: !isKey)
        }
        guard status == 429 || code == "RESOURCE_EXHAUSTED" else {
            throw TranslateError(text: "Gemini báo lỗi \(status)" + tail, rest: status >= 500 ? 300 : 60, isServer: status >= 500)
        }
        var retry = http?.value(forHTTPHeaderField: "Retry-After").flatMap { Double($0) } ?? 0
        if retry == 0, let m = lower.firstMatch(of: #/retry in ([0-9.]+)s/#) { retry = Double(m.1) ?? 0 }
        // "limit: 0": khoá này không có lượt miễn phí nào cho mô hình đó
        let daily = ["perday", "per day", "requests_per_day", "daily"].contains(where: { lower.contains($0) })
            || lower.contains(#/limit:\s*0\b/#)
        throw TranslateError(
            text: daily ? "Đã hết lượt gọi Gemini hôm nay" : "Gemini đang giới hạn tốc độ, chờ chút",
            exhausted: daily,
            retry: retry > 0 ? retry : 30
        )
    }
}
