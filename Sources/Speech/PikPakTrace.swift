import Foundation

/// Số đo của lượt PikPak nghe gần nhất: nối bao lâu, chữ về chậm bao nhiêu. Chỉ có con số, không ghi lời phim hay tên
/// phim, để chép gửi đi được.
final class PikPakTrace: @unchecked Sendable {
    static let shared = PikPakTrace()

    enum Step: String, CaseIterable {
        case sound = "mở được tiếng phim", node = "xin được chỗ gửi", first = "VLC đọc ra tiếng", open = "máy chủ trả lời", sent = "gửi khúc tiếng đầu"
        case draft = "chữ gốc đầu (nháp)", spoken = "chữ gốc đầu (chốt)", viDraft = "chữ dịch đầu (nháp)", vi = "chữ dịch đầu (chốt)"
        case go = "đủ chữ, phim chạy tiếp", shown = "chữ đầu lên hình"
    }

    private let lock = NSLock()
    private var began = Date()
    private var marks: [Step: Double] = [:]
    private var spoken = 0, vi = 0, viDraft = 0, viTimed = 0, lines = 0
    private var lags: [Double] = [], lates: [Double] = []
    private var kind = "", from: Int64 = 0, firstAt: Int64?, messages = 0
    private var kinds: Set<String> = []
    private var shift: Int64?
    private var origin = "", copy = "", notes: [String] = []
    /// Tên các mục máy chủ trả về, và bộ nghe, bộ dịch nếu nó có nói: để biết app mình và app PikPak có dùng chung một loại không.
    private var fields: [String: Set<String>] = [:], engines: Set<String> = []

    func begin() {
        lock.withLock {
            began = Date()
            marks = [:]
            (spoken, vi, viDraft, viTimed, lines, lags, kinds, shift) = (0, 0, 0, 0, 0, [], [], nil)
            (lates, firstAt, messages, origin, copy) = ([], nil, 0, "", "")
            (fields, engines, notes) = ([:], [], [])
        }
    }

    func start(_ kind: String, at place: Int64) { lock.withLock { (self.kind, from) = (kind, place) } }

    /// Lấy tiếng từ đâu; chỉ ghi loại file và cỡ khúc, không ghi tên hay link.
    func source(_ text: String) { lock.withLock { if origin.isEmpty { origin = text } } }

    /// Việc phải làm trước khi có tiếng, mỗi việc tốn bao lâu.
    func note(_ text: String) { lock.withLock { if notes.count < 10 { notes.append(text) } } }

    func film(_ text: String) { lock.withLock { copy = text } }

    /// Chỉ giữ tên mục và giá trị của các mục nói về loại máy; không giữ lời phim, mã phim hay địa chỉ.
    func shape(_ what: String, _ body: [String: Any]) {
        lock.withLock {
            fields[what, default: []].formUnion(body.keys.prefix(30))
            for key in ["protocol", "provider", "model", "engine", "asr_provider", "translation_provider", "version", "source"] {
                if let value = body[key], engines.count < 8 { engines.insert(key + " " + String("\(value)".prefix(30))) }
            }
        }
    }

    /// Máy chủ giao cho máy dịch nào, biết sẵn phim nói tiếng gì chưa, có nhờ app dò tiếng không. Chỉ giữ chữ và số ngắn:
    /// địa chỉ, mã dài thì ghi "có" chứ không chép ra.
    func node(_ body: [String: Any]) {
        func plain(_ value: Any, _ depth: Int = 0) -> String {
            switch value {
            case is NSNull: return "trống"
            case let text as String:
                if text.isEmpty { return "trống" }
                return text.count > 24 || text.contains("/") || text.contains("@") ? "có (\(text.count) chữ)" : text
            case let list as [Any]: return depth > 1 ? "\(list.count) mục" : "[" + list.prefix(6).map { plain($0, depth + 1) }.joined(separator: ", ") + "]"
            case let map as [String: Any]:
                return depth > 1 ? "\(map.count) mục" : "{" + map.sorted { $0.key < $1.key }.prefix(8).map { $0.key + ": " + plain($0.value, depth + 1) }.joined(separator: ", ") + "}"
            default: return String("\(value)".prefix(24))
            }
        }
        for key in ["name", "source_language", "source_language_detection"] {
            if let value = body[key] { note("máy chủ, \(key): " + plain(value)) }
        }
    }

    /// Một tin chữ vừa về. `sent`: tiếng đã gửi quá đầu câu bao nhiêu; `film`: phim đã qua đầu câu bao nhiêu (mili giây).
    func line(sent: Int64?, film: Int64?, at: Int64?) {
        lock.withLock {
            messages += 1
            if firstAt == nil { firstAt = at }
            if let sent, let film, lags.count < 5000 {
                lags.append(Double(sent) / 1000)
                lates.append(Double(film) / 1000)
            }
        }
    }

    func mark(_ step: Step) {
        lock.withLock { if marks[step] == nil { marks[step] = Date().timeIntervalSince(began) } }
    }

    func token(isVi: Bool, isFinal: Bool, isTimed: Bool) {
        mark(isVi ? (isFinal ? .vi : .viDraft) : (isFinal ? .spoken : .draft))
        lock.withLock {
            if isVi && isTimed { viTimed += 1 }
            if isVi && !isFinal { viDraft += 1 }
            if isVi && isFinal { vi += 1 }
            if !isVi && isFinal { spoken += 1 }
        }
    }

    func message(_ kind: String) { lock.withLock { if kinds.count < 12 { kinds.insert(kind.isEmpty ? "?" : kind) } } }
    func clock(_ value: Int64) { lock.withLock { shift = value } }
    func cut(_ count: Int) { lock.withLock { lines += count } }

    func text() -> String {
        lock.withLock {
            func n(_ x: Double) -> String { String(format: "%.1f", x) }
            var out = ["\(kind.isEmpty ? "PikPak" : kind) · Bản \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?")"]
            out.append("bắt đầu ở giây \(from / 1000) của phim, câu đầu tiên ở giây " + (firstAt.map { String($0 / 1000) } ?? "?"))
            if !origin.isEmpty { out.append("tiếng lấy từ: " + [copy, origin].filter { !$0.isEmpty }.joined(separator: ", ")) }
            out += notes
            out += Step.allCases.map { "\($0.rawValue): " + (marks[$0].map { n($0) + " giây" } ?? "chưa có") }
            out.append("mảnh chốt: gốc \(spoken), dịch \(vi) (có giờ \(viTimed), nháp \(viDraft)); \(messages) tin, \(lines) dòng xong")
            for (name, list) in [("chữ về sau khi gửi đầu câu", lags.sorted()), ("chữ về so với phim (số âm là sớm hơn lời nói)", lates.sorted())] where !list.isEmpty {
                out.append("\(name): giữa \(n(list[list.count / 2])) giây, chậm nhất \(n(list[list.count - 1])) giây")
            }
            out.append("đồng hồ máy chủ: " + (shift.map { $0 == 0 ? "theo giờ phim" : "đếm riêng" } ?? "chưa rõ") + "; loại tin: " + kinds.sorted().joined(separator: ", "))
            if !engines.isEmpty { out.append("loại máy: " + engines.sorted().joined(separator: ", ")) }
            for (what, names) in fields.sorted(by: { $0.key < $1.key }) { out.append("mục trong \(what): " + names.sorted().joined(separator: ", ")) }
            return out.joined(separator: "\n")
        }
    }
}
