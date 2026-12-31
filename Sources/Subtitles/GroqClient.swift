import Foundation

/// Dịch bằng Groq, bằng khoá riêng của Sơn. Chuyển từ `Groq.java`.
actor GroqClient {
    static let keyName = "groq.key"
    private static let url = URL(string: "https://api.groq.com/openai/v1/chat/completions")!
    static let models = ["openai/gpt-oss-120b", "qwen/qwen3.8-27b"]
    /// Mô hình chọn trong Cài đặt.
    static var model: String {
        let saved = UserDefaults.standard.string(forKey: Options.groqModel) ?? ""
        return models.contains(saved) ? saved : models[0]
    }
    /// Trang hạn mức của Groq (xem 24/12/2026) ghi 10 lần một phút, 100 lần một ngày; chậm hơn một chút cho chắc.
    private static let gap = 6.3
    private static let outKey = "groq.out"

    private var nextCall = Date.distantPast

    var isOut: Bool { UserDefaults.standard.string(forKey: Self.outKey) == TranslateFormat.day("UTC") }

    func keyChanged() { UserDefaults.standard.removeObject(forKey: Self.outKey) }

    /// Số lần đã gọi hôm nay, ngày tính theo giờ quốc tế như Groq.
    var usedToday: Int {
        let d = UserDefaults.standard
        return d.string(forKey: "groq.day") == TranslateFormat.day("UTC") ? d.integer(forKey: "groq.calls") : 0
    }

    private func count(_ more: Int = 1) {
        let n = max(0, usedToday + more), d = UserDefaults.standard
        d.set(TranslateFormat.day("UTC"), forKey: "groq.day")
        d.set(n, forKey: "groq.calls")
    }

    func translate(context: [TranslateContext], lines: [String], source: String, heard: Bool, names: [FixedName] = []) async throws -> [String?] {
        guard let key = Keychain.string(Self.keyName) else {
            throw TranslateError(text: "Chưa có khoá Groq", badKey: true)
        }
        let input = try TranslateFormat.input(context: context, lines: lines)
        let messages: [[String: String]] = [
            ["role": "system", "content": TranslateFormat.system(source: source, heard: heard, fixed: names)
                + " Wrap the array as {\"items\": [...]} so the reply is one JSON object."],
            ["role": "user", "content": input],
        ]
        var body: JSONMap = [
            "model": Self.model,
            "temperature": 0.2,
            "messages": messages,
            "response_format": ["type": "json_object"],
            // Qwen không có mức "low": tắt hẳn phần nghĩ.
            "reasoning_effort": Self.model.contains("qwen") ? "none" : "low",
        ]
        try await takeTurn()
        do {
            return try TranslateFormat.parse(try await post(body, key: key), count: lines.count)
        } catch let error as TranslateError where !error.exhausted && !error.badKey {
            // Có mô hình không nhận hai mục này: gửi lại không kèm, một lần.
            let m = error.text.lowercased()
            guard !error.refused, m.contains("response_format") || m.contains("json") || m.contains("reasoning") else { throw error }
            body["response_format"] = nil
            body["reasoning_effort"] = nil
            try await takeTurn()
            return try TranslateFormat.parse(try await post(body, key: key), count: lines.count)
        }
    }

    private func takeTurn() async throws {
        let start = max(Date(), nextCall)
        nextCall = start.addingTimeInterval(Self.gap)
        let wait = start.timeIntervalSinceNow
        if wait > 0 { try await Task.sleep(for: .seconds(wait)) }
    }

    private func post(_ body: JSONMap, key: String) async throws -> String {
        var request = URLRequest(url: Self.url)
        request.httpMethod = "POST"
        request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        count()
        let data: Data, response: URLResponse
        do { (data, response) = try await TranslateFormat.data(for: request, within: 60) } catch {
            if error is URLError { count(-1) } // mất mạng, chưa gửi được gì
            throw error
        }
        let http = response as? HTTPURLResponse
        let status = http?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw refused(status, data, http?.value(forHTTPHeaderField: "Retry-After"))
        }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? JSONMap
        let text = json?.list("choices").first?.object("message")?.text("content") ?? ""
        if text.isEmpty { throw TranslateError(text: "Groq không trả bản dịch", retry: 5, refused: true) }
        return text
    }

    private func refused(_ status: Int, _ data: Data, _ after: String?) -> TranslateError {
        let (message, _, lower) = TranslateFormat.errorMessage(data)
        let tail = message.isEmpty ? "" : ": " + message
        if status == 401 || status == 403 {
            return TranslateError(text: "Groq từ chối khoá (\(status))" + tail, badKey: true)
        }
        guard status == 429 else { return TranslateError(text: "Groq báo lỗi \(status)" + tail) }
        var retry = after.flatMap { Double($0) } ?? 0
        if retry == 0, let m = lower.firstMatch(of: #/try again in (?:(\d+)m)?([0-9.]+)s/#) {
            retry = (m.1.flatMap { Double($0) } ?? 0) * 60 + (Double(m.2) ?? 0)
        }
        let daily = lower.contains("per day") || lower.contains("(rpd)") || lower.contains("(tpd)") || retry > 900
        if daily { UserDefaults.standard.set(TranslateFormat.day("UTC"), forKey: Self.outKey) }
        return TranslateError(
            text: daily ? "Đã hết lượt gọi Groq hôm nay" : "Groq đang giới hạn tốc độ, chờ chút",
            exhausted: daily,
            retry: retry > 0 ? retry : 20
        )
    }
}
