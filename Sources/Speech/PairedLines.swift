import Foundation

/// Ghép chữ khi PikPak vừa nghe vừa dịch. Máy chủ thật (số đo 29/12) chỉ gửi bản dịch, mỗi tin một câu có giờ sẵn. Phần
/// ghép với lời gốc để phòng khi nó gửi kiểu Soniox: chữ gốc kèm giờ, rồi tới bản dịch của đúng khúc đó (không có giờ riêng). Khúc sau bắt đầu thì khúc trước đã xong; khúc đang mở thì hiện tạm bằng `draft`.
struct PairedLines {
    private var parts: [(start: Int64, end: Int64, text: String)] = []
    private var vi = ""
    /// Khúc vừa cắt xong ở đâu, để bản dịch tới không kèm chữ gốc thì nối tiếp vào đó.
    private(set) var lastEnd: Int64 = -1

    var start: Int64? { parts.first?.start }
    var end: Int64? { parts.last?.end }
    /// Đang có câu dịch mà không kèm lời gốc.
    var isAlone: Bool { !parts.isEmpty && parts.allSatisfy { $0.text.isEmpty } }
    var isTranslated: Bool { !vi.isEmpty }
    /// Bản dịch đã trọn câu.
    var isSettled: Bool { Self.endsSentence(vi) }
    /// Còn câu gốc chưa thấy bản dịch: chờ thêm, cắt sớm thì câu dịch tới sau mất giờ của nó.
    var isBehind: Bool { Self.sentences(vi).count < parts.count }

    mutating func hear(_ text: String, _ start: Int64, _ end: Int64) -> [Cue] {
        var out: [Cue] = []
        if let last = parts.last, isTranslated,
           Self.endsSentence(vi) || Self.endsSentence(last.text) || start - last.end > 700 || last.text.count > 60 || vi.count > 80 { out = cut() }
        if let last = parts.last, start - last.end <= 700, last.text.count <= 60, !Self.endsSentence(last.text) {
            parts[parts.count - 1].text += text
            parts[parts.count - 1].end = max(last.end, end)
        } else { parts.append((start, max(end, start + 200), text)) }
        return out
    }

    /// `at`, `until`: giờ dùng khi máy chủ không gửi chữ gốc. Lúc đó không có khúc gốc nào báo hết câu, nên tự cắt.
    @discardableResult
    mutating func translate(_ text: String, at: Int64, until: Int64? = nil) -> [Cue] {
        var out: [Cue] = []
        if isAlone, let first = text.first, let last = parts.last,
           until != nil && at - last.end > 1200 || (isSettled ? first.isWhitespace || first.isLetter : vi.count > (first.isWhitespace ? 80 : 160)) { out = cut() }
        if parts.isEmpty {
            let from = until == nil ? max(at, lastEnd) : at
            parts = [(from, max(from + 800, until ?? from + 1500), "")]
        }
        vi += text
        if isAlone { parts[0].end = max(parts[0].end, until ?? parts[0].start + min(6000, Int64(vi.count) * 60)) }
        return out
    }

    /// Phần dịch đã có của khúc đang mở, để hiện ngay. `pending` là chữ máy chủ chưa chốt.
    func draft(_ pending: String, at: Int64) -> [Cue] {
        let target = Self.spaced(vi + pending).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !target.isEmpty else { return [] }
        let from = max(at, lastEnd)
        let own = parts.isEmpty ? [(start: from, end: from + 1500, text: "")] : parts
        let said = Self.sentences(target)
        // Câu gốc thường tới trước bản dịch vài câu: dịch tới câu nào hiện câu đó.
        if said.count <= own.count { return zip(own, said).flatMap { Self.lines($0.text, $1, $0.start, $0.end) } }
        return Self.lines(own.map(\.text).joined(separator: " "), target, own[0].start, own[own.count - 1].end)
    }

    mutating func cut() -> [Cue] {
        lastEnd = max(lastEnd, parts.last?.end ?? -1)
        defer { (parts, vi) = ([], "") }
        let target = Self.spaced(vi).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !target.isEmpty else { return parts.flatMap { SpeechText.cues(HeardWords.tidy($0.text), from: $0.start, to: $0.end) } }
        let said = Self.sentences(target)
        // Số câu khớp thì mỗi câu một dòng; lệch thì gộp cả khúc, thà dòng dài còn hơn dịch nằm nhầm chỗ.
        if said.count == parts.count { return zip(parts, said).flatMap { Self.lines($0.text, $1, $0.start, $0.end) } }
        guard let first = parts.first, let last = parts.last else { return [] }
        return Self.lines(parts.map(\.text).joined(separator: " "), target, first.start, last.end)
    }

    /// Một câu thành một dòng; dài quá thì chia đều theo thời gian, không cắt giữa chữ.
    private static func lines(_ raw: String, _ vi: String, _ start: Int64, _ end: Int64) -> [Cue] {
        let text = HeardWords.tidy(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        // Khúc chỉ có tiếng thở thì bỏ cả bản dịch.
        if !text.isEmpty && HeardWords.skipsSounds && HeardWords.isOnlySound(text) { return [] }
        let words = vi.split(separator: " ").map(String.init)
        let count = min(max(1, Int((Double(vi.count) / 84).rounded(.up)), Int((end - start) / 9000)), max(1, words.count / 3))
        guard count > 1 else { return [Cue(start: start, end: end, text: text.isEmpty ? vi : text, vi: vi)] }
        let source = Array(text)
        return (0..<count).map { i in
            let own = words[(words.count * i / count)..<(words.count * (i + 1) / count)].joined(separator: " ")
            let from = String(source[(source.count * i / count)..<(source.count * (i + 1) / count)]).trimmingCharacters(in: .whitespaces)
            return Cue(start: start + (end - start) * Int64(i) / Int64(count), end: start + (end - start) * Int64(i + 1) / Int64(count), text: from.isEmpty ? own : from, vi: own)
        }
    }

    /// Máy chủ nối hai khúc hay thiếu dấu cách sau dấu câu: "này,người". Dấu chấm thì chỉ thêm khi sau nó viết hoa, để yên "v.v".
    static func spaced(_ text: String) -> String {
        text.replacing(#/(\p{L})([,;:!?…])(?=\p{L})/#) { "\($0.output.1)\($0.output.2) " }.replacing(#/(\p{Ll})\.(?=\p{Lu})/#) { "\($0.output.1). " }
    }

    private static func sentences(_ text: String) -> [String] {
        var out: [String] = [], now = ""
        for word in text.split(separator: " ") {
            now += (now.isEmpty ? "" : " ") + word
            if endsSentence(now) {
                out.append(now)
                now = ""
            }
        }
        if !now.isEmpty { out.append(now) }
        return out
    }

    static func endsSentence(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespaces).last.map { ".?!。？！…".contains($0) } ?? false
    }
}
