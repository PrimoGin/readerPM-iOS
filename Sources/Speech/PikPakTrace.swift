import Foundation

/// Số đo của lượt PikPak nghe gần nhất: nối bao lâu, chữ về chậm bao nhiêu. Chỉ có con số, không ghi lời phim hay tên
/// phim, để chép gửi đi được.
final class PikPakTrace: @unchecked Sendable {
    static let shared = PikPakTrace()

    enum Step: String, CaseIterable {
        case sound = "mở được tiếng phim", node = "xin được chỗ gửi", first = "VLC đọc ra tiếng", open = "máy chủ trả lời", sent = "gửi khúc tiếng đầu"
        case draft = "chữ gốc đầu (nháp)", spoken = "chữ gốc đầu (chốt)", viDraft = "chữ dịch đầu (nháp)", vi = "chữ dịch đầu (chốt)"
        case shown = "chữ đầu lên hình"
    }

    private let lock = NSLock()
    private var began = Date()
    private var marks: [Step: Double] = [:]
    private var spoken = 0, vi = 0, viDraft = 0, viTimed = 0, lines = 0
    private var lags: [Double] = [], lates: [Double] = []
    private var kind = "", from: Int64 = 0, firstAt: Int64?, messages = 0
    private var kinds: Set<String> = []
    private var shift: Int64?
    private var origin = ""

    func begin() {
        lock.withLock {
            began = Date()
            marks = [:]
            (spoken, vi, viDraft, viTimed, lines, lags, kinds, shift) = (0, 0, 0, 0, 0, [], [], nil)
            (lates, firstAt, messages, origin) = ([], nil, 0, "")
        }
    }

    func start(_ kind: String, at place: Int64) { lock.withLock { (self.kind, from) = (kind, place) } }

    /// Lấy tiếng từ đâu; chỉ ghi loại file và cỡ khúc, không ghi tên hay link.
    func source(_ text: String) { lock.withLock { if origin.isEmpty { origin = text } } }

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
            if !origin.isEmpty { out.append("tiếng lấy từ: " + origin) }
            out += Step.allCases.map { "\($0.rawValue): " + (marks[$0].map { n($0) + " giây" } ?? "chưa có") }
            out.append("mảnh chốt: gốc \(spoken), dịch \(vi) (có giờ \(viTimed), nháp \(viDraft)); \(messages) tin, \(lines) dòng xong")
            for (name, list) in [("chữ về sau khi gửi đầu câu", lags.sorted()), ("chữ về so với phim (số âm là sớm hơn lời nói)", lates.sorted())] where !list.isEmpty {
                out.append("\(name): giữa \(n(list[list.count / 2])) giây, chậm nhất \(n(list[list.count - 1])) giây")
            }
            out.append("đồng hồ máy chủ: " + (shift.map { $0 == 0 ? "theo giờ phim" : "đếm riêng" } ?? "chưa rõ") + "; loại tin: " + kinds.sorted().joined(separator: ", "))
            return out.joined(separator: "\n")
        }
    }
}
