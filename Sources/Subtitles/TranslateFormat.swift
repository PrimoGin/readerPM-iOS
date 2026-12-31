import Foundation

struct TranslateError: LocalizedError {
    let text: String
    /// Hết lượt tới ngày mai.
    var exhausted = false
    var badKey = false
    /// Nên chờ mấy giây rồi thử lại.
    var retry: Double = 15
    /// Để mô hình này nghỉ bao nhiêu giây, trong lúc đó mô hình khác dịch.
    var rest: Double = 60
    /// Lỗi của máy chủ, không tính vào lượt trong ngày.
    var isServer = false
    /// Mô hình có trả lời mà không chịu dịch đoạn này.
    var refused = false
    /// Chỉ mô hình này bị từ chối, khoá có thể vẫn dùng được với mô hình khác.
    var isModel = false

    var errorDescription: String? { text }
}

/// Câu đã dịch trước đó, gửi kèm cho mô hình hiểu mạch chuyện.
struct TranslateContext: Sendable {
    let text: String
    let done: String
}

/// Lời dặn và khuôn JSON dùng chung cho Groq và Gemini. Chuyển từ `Gemini.java`.
enum TranslateFormat {
    /// `source`: tiếng của phim ("zh", "ja", "ko", "en", "" chưa biết), quyết định cách viết tên riêng.
    /// `heard`: câu do máy nghe ra (phụ đề AI), có thể sai chữ.
    /// `fixed`: bảng tên riêng của anh, đứng trên cách viết tên mặc định.
    static func system(source: String, heard: Bool, fixed: [FixedName] = []) -> String {
        let names: String
        switch source {
        case "zh", "yu":
            names = "write Chinese names of people, places, sects, martial arts moves and treasures in their "
                + "Sino-Vietnamese (Hán-Việt) reading with capitals, e.g. 李逍遥 -> Lý Tiêu Dao, 峨眉派 -> phái Nga Mi, "
                + "never in Pinyin; translate idioms and lines of poetry by their meaning (a well-known Hán-Việt idiom "
                + "may stay as it is)"
        case "ja":
            names = "write Japanese names in romaji (e.g. Tanaka Yuki), never translate their meaning, and leave out "
                + "honorifics like -san or -chan unless they matter"
        default:
            names = "keep names as they are"
        }
        return "You translate film subtitles into natural, spoken Vietnamese. "
            + "The input is JSON: \"context\" holds earlier lines with their translations (for reference only, "
            + "do not return them) and \"lines\" holds the lines to translate, each with an index i. "
            + (heard
                ? "The lines come from automatic speech recognition and may contain mistakes or cut sentences: "
                    + "use the context to guess what was meant. "
                : "A sentence may run over several lines: use the lines around it and the context to understand it. ")
            + "Keep each translation short like a subtitle, " + names
            + ", and pick Vietnamese pronouns that fit the speakers when the context shows them."
            + NameList.order(fixed)
            + " Return a JSON array with exactly one object {\"i\": index, \"t\": translation} for every input line, "
            + "in the same order, and nothing else."
    }

    static func input(context: [TranslateContext], lines: [String]) throws -> String {
        let body: JSONMap = [
            "context": context.map { ["text": $0.text, "translation": $0.done] },
            "lines": lines.enumerated().map { ["i": $0.offset, "text": $0.element] as JSONMap },
        ]
        return String(decoding: try JSONSerialization.data(withJSONObject: body), as: UTF8.self)
    }

    /// Một bản dịch cho mỗi câu; `nil` ở câu bị thiếu, để hỏi lại. Nhận mảng trần hoặc mảng nằm trong một object.
    static func parse(_ reply: String, count: Int) throws -> [String?] {
        var s = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("```") {
            s = s.replacing(#/^```[a-zA-Z]*\s*/#, with: "").replacing(#/\s*```$/#, with: "")
        }
        let json = try? JSONSerialization.jsonObject(with: Data(s.utf8))
        let items = json as? [JSONMap] ?? (json as? JSONMap)?.values.lazy.compactMap { $0 as? [JSONMap] }.first
        var out = [String?](repeating: nil, count: count)
        if let items {
            var loose: [String] = []
            for item in items {
                let t = item.text("t").trimmingCharacters(in: .whitespacesAndNewlines)
                if let i = (item["i"] as? NSNumber)?.intValue ?? Int(item.text("i")), out.indices.contains(i) {
                    out[i] = t
                } else {
                    loose.append(t)
                }
            }
            if loose.count == count { for i in out.indices where out[i] == nil { out[i] = loose[i] } }
        } else {
            // Trả lời bị cắt ngang: nhặt những cặp còn nguyên.
            for m in s.matches(of: #/\{\s*"i"\s*:\s*(\d+)\s*,\s*"t"\s*:\s*("(?:[^"\\]|\\.)*")/#) {
                guard let i = Int(m.1), out.indices.contains(i), out[i] == nil,
                      let list = try? JSONSerialization.jsonObject(with: Data("[\(m.2)]".utf8)) as? [String],
                      let t = list.first else { continue }
                out[i] = t.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        if out.allSatisfy({ $0 == nil }) { throw TranslateError(text: "Bản dịch trả về không đọc được", retry: 5, rest: 600, refused: true) }
        return out
    }

    /// Phần báo lỗi chung của hai dịch vụ: `{"error": {"message": ...}}`.
    static func errorMessage(_ data: Data) -> (message: String, status: String, lower: String) {
        let error = ((try? JSONSerialization.jsonObject(with: data)) as? JSONMap)?.object("error")
        let raw = String(decoding: data, as: UTF8.self)
        let message = error?.text("message") ?? ""
        return (message, error?.text("status") ?? "", (message + " " + raw).lowercased())
    }

    static let http: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 90
        return URLSession(configuration: c)
    }()

    /// Chờ trả lời tối đa bấy nhiêu giây. Quá thì báo như một lỗi của bộ dịch để mô hình khác làm thay, chứ không như mất mạng.
    static func data(for request: URLRequest, within seconds: Double) async throws -> (Data, URLResponse) {
        let slow = TranslateError(text: "Bộ dịch trả lời quá chậm", retry: 5, rest: 600)
        return try await withThrowingTaskGroup(of: (Data, URLResponse)?.self) { group in
            group.addTask {
                do { return try await http.data(for: request) } catch let error as URLError where error.code == .timedOut { throw slow }
            }
            group.addTask {
                try await Task.sleep(for: .seconds(seconds))
                return nil
            }
            defer { group.cancelAll() }
            guard let first = try await group.next(), let got = first else { throw slow }
            return got
        }
    }

    /// Ước số token: chữ Hán, kana, hangul mỗi chữ một token, chữ Latin ba chữ một token.
    static func tokens(_ text: String) -> Int {
        let dense = text.unicodeScalars.reduce(0) { $0 + ($1.value >= 0x2E80 ? 1 : 0) }
        return dense + (text.unicodeScalars.count - dense) / 3
    }

    /// Ngày theo giờ của máy chủ, để biết khi nào lượt được tính lại.
    static func day(_ zone: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: zone)
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
}
