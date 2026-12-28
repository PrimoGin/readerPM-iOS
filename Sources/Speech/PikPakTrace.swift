import Foundation

/// Số đo của lượt PikPak nghe gần nhất: nối bao lâu, chữ về chậm bao nhiêu. Chỉ có con số, không ghi lời phim hay tên
/// phim, để chép gửi đi được.
final class PikPakTrace: @unchecked Sendable {
    static let shared = PikPakTrace()

    enum Step: String, CaseIterable {
        case sound = "mở được tiếng phim", node = "xin được chỗ gửi", open = "máy chủ trả lời", sent = "gửi khúc tiếng đầu"
        case draft = "chữ gốc đầu (nháp)", spoken = "chữ gốc đầu (chốt)", viDraft = "chữ dịch đầu (nháp)", vi = "chữ dịch đầu (chốt)"
        case shown = "chữ đầu lên hình"
    }

    private let lock = NSLock()
    private var began = Date()
    private var marks: [Step: Double] = [:]
    private var spoken = 0, vi = 0, viDraft = 0, viTimed = 0, lines = 0
    private var lags: [Double] = []
    private var kinds: Set<String> = []
    private var shift: Int64?

    func begin() {
        lock.withLock {
            began = Date()
            marks = [:]
            (spoken, vi, viDraft, viTimed, lines, lags, kinds, shift) = (0, 0, 0, 0, 0, [], [], nil)
        }
    }

    func mark(_ step: Step) {
        lock.withLock { if marks[step] == nil { marks[step] = Date().timeIntervalSince(began) } }
    }

    /// Một mảnh chữ vừa về. `lag`: tiếng đã gửi đi trước mảnh này bao nhiêu mili giây.
    func token(isVi: Bool, isFinal: Bool, isTimed: Bool, lag: Int64?) {
        mark(isVi ? (isFinal ? .vi : .viDraft) : (isFinal ? .spoken : .draft))
        lock.withLock {
            if isVi && isTimed { viTimed += 1 }
            if isVi && !isFinal { viDraft += 1 }
            if isVi && isFinal { vi += 1 }
            if !isVi && isFinal { spoken += 1 }
            if let lag, lags.count < 5000 { lags.append(Double(lag) / 1000) }
        }
    }

    func message(_ kind: String) { lock.withLock { if kinds.count < 12 { kinds.insert(kind.isEmpty ? "?" : kind) } } }
    func clock(_ value: Int64) { lock.withLock { shift = value } }
    func cut(_ count: Int) { lock.withLock { lines += count } }

    func text() -> String {
        lock.withLock {
            func n(_ x: Double) -> String { String(format: "%.1f", x) }
            var out = ["PikPak nghe · Bản \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?")"]
            out += Step.allCases.map { "\($0.rawValue): " + (marks[$0].map { n($0) + " giây" } ?? "chưa có") }
            out.append("mảnh chốt: gốc \(spoken), dịch \(vi) (có giờ \(viTimed), nháp \(viDraft)); \(lines) dòng xong")
            let sorted = lags.sorted()
            if !sorted.isEmpty { out.append("tiếng gửi trước chữ: giữa \(n(sorted[sorted.count / 2])) giây, nhiều nhất \(n(sorted[sorted.count - 1])) giây") }
            out.append("đồng hồ máy chủ: " + (shift.map { $0 == 0 ? "theo giờ phim" : "đếm riêng" } ?? "chưa rõ") + "; loại tin: " + kinds.sorted().joined(separator: ", "))
            return out.joined(separator: "\n")
        }
    }
}
