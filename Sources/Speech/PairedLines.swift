import Foundation

/// Ghép lời gốc với bản dịch khi PikPak vừa nghe vừa dịch. Máy chủ gửi từng khúc: chữ gốc kèm giờ, rồi tới bản dịch của
/// đúng khúc đó (không có giờ riêng). Khúc sau bắt đầu thì khúc trước đã xong.
struct PairedLines {
    private var parts: [(start: Int64, end: Int64, text: String)] = []
    private var vi = ""

    var start: Int64? { parts.first?.start }
    var end: Int64? { parts.last?.end }
    var isTranslated: Bool { !vi.isEmpty }
    /// Bản dịch đã trọn câu.
    var isSettled: Bool { Self.endsSentence(vi) }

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

    /// `at`: giờ dùng tạm khi máy chủ không gửi chữ gốc.
    mutating func translate(_ text: String, at: Int64) {
        if parts.isEmpty { parts = [(at, at + 1500, "")] }
        vi += text
    }

    mutating func cut() -> [Cue] {
        defer { (parts, vi) = ([], "") }
        let target = vi.split(whereSeparator: \.isWhitespace).joined(separator: " ")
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
