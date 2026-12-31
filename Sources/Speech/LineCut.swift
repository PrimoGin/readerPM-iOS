import Foundation

/// Cắt một đoạn nghe được thành các dòng phụ đề. Bộ nghe ít chấm phẩy (Haas-ja) làm câu tiếng Nhật bị cắt giữa từ và có dòng
/// đứng tới 16 giây. Nên câu Nhật, Trung, Hàn cắt ở dấu, rồi ở chỗ hết cụm từ, nói chậm thì dòng ngắn hơn; giờ của từng dòng chia
/// theo chỗ có tiếng nói, bỏ khoảng lặng. Chuyển từ `LineCut.java`.
enum LineCut {
    private static let most = 24, least = 8
    /// Lúc đang có người nói, một dòng không nên đứng lâu hơn chừng này.
    private static let slow: Int64 = 6000
    private static let marks = Set("。！？!?.,，、;；")
    /// Đuôi cụm từ viết toàn hiragana.
    private static let ends = ["です", "ます", "ました", "ません", "でした", "ですね", "ますね", "ですよ", "けど", "から", "ので", "のに", "って", "とか", "たり", "ても",
                               "じゃん", "だよね", "ですか", "ますか"].map { Array($0) }
    /// Chữ hay dính với từ đứng trước.
    private static let goesOn = Set("ねよかがしもんのとたてなみくさはをにでけばりるれっゃゅょぁぃぅぇぉー")
    /// Không bao giờ đứng đầu dòng.
    private static let notFirst = Set("ゃゅょぁぃぅぇぉっんーャュョァィゥェォッンをがはに」』）)…・々")
    private static let joins = Set("はがをにでともねよかのへてらばどしり")

    private static func code(_ c: Character) -> UInt32 { c.unicodeScalars.first?.value ?? 0 }
    private static func isHira(_ c: Character) -> Bool { (0x3041...0x3096).contains(code(c)) }
    private static func isKata(_ c: Character) -> Bool { (0x30A1...0x30FE).contains(code(c)) }
    private static func isHan(_ c: Character) -> Bool { (0x3400...0x9FFF).contains(code(c)) || c == "々" || (0xF900...0xFAFF).contains(code(c)) }
    private static func isHangul(_ c: Character) -> Bool { (0xAC00...0xD7A3).contains(code(c)) }
    private static func trim(_ s: ArraySlice<Character>) -> [Character] { Array(String(s).trimmingCharacters(in: .whitespacesAndNewlines)) }

    /// `ms`: trong đoạn có bao lâu là tiếng nói.
    static func split(_ text: String, ms: Int64) -> [String] {
        let all = Array(text)
        return all.contains { isHira($0) || isKata($0) || isHan($0) || isHangul($0) } ? asian(all, ms).map { String($0) } : words(text)
    }

    /// Tiếng viết có dấu cách: cắt ở dấu, hoặc ở dấu cách khi dòng đã dài.
    private static func words(_ text: String) -> [String] {
        let most = 46, least = 16
        guard text.count > most else { return [text] }
        var out: [String] = [], now = ""
        for c in text {
            now.append(c)
            if c == " ", now.count >= most || (now.count > least && endsWithMark(now)) {
                out.append(now.trimmingCharacters(in: .whitespaces))
                now = ""
            }
        }
        let rest = now.trimmingCharacters(in: .whitespaces)
        if !rest.isEmpty { if rest.count < least / 2, let last = out.popLast() { out.append(last + " " + rest) } else { out.append(rest) } }
        return out
    }

    /// Các chữ tới dấu cách này kết thúc bằng dấu câu, có thể kèm dấu đóng ngoặc: "1,000" hay "nữa..." thì giữ nguyên.
    private static func endsWithMark(_ text: String) -> Bool {
        text.dropLast().last { !"\"'”’»)]".contains($0) }.map { marks.contains($0) } ?? false
    }

    /// Dấu chấm, phẩy nằm trong con số: "1,000", "3.5".
    private static func isInNumber(_ t: [Character], _ i: Int) -> Bool {
        i > 0 && i + 1 < t.count && ".,，".contains(t[i]) && t[i - 1].isNumber && t[i + 1].isNumber
    }

    private static func asian(_ t: [Character], _ ms: Int64) -> [[Character]] {
        let most = ms > slow ? max(least, min(self.most, Int(Int64(t.count) * slow / ms))) : self.most
        guard t.count > most else { return [t] }
        var out: [[Character]] = [], from = 0
        for i in t.indices {
            let isLast = i == t.count - 1
            // Mấy dấu liền nhau thì đi cùng nhau.
            guard isLast || (marks.contains(t[i]) && i + 1 - from >= min(least, most) && !marks.contains(t[i + 1]) && !isInNumber(t, i)) else { continue }
            let run = trim(t[from...i])
            from = i + 1
            if run.isEmpty { continue }
            if isLast, run.count < least / 2, let last = out.popLast() { out.append(last + run) } else { out += phrases(run, most) }
        }
        return out
    }

    /// Đoạn không có dấu nào dùng được: cắt ở chỗ hết cụm từ, các dòng dài gần bằng nhau.
    private static func phrases(_ run: [Character], _ most: Int) -> [[Character]] {
        var s = run, out: [[Character]] = []
        while s.count > most + most / 4 {
            let want = s.count / ((s.count + most - 1) / most), last = min(s.count - 4, most + most / 4)
            guard last >= 4 else { break }
            var best = 4, top = -Double.infinity
            for i in 4...last {
                let value = Double(score(s, i)) - 1.2 * Double(abs(i - want))
                if value > top { (top, best) = (value, i) }
            }
            out.append(trim(s[..<best]))
            s = trim(s[best...])
        }
        if !s.isEmpty { out.append(s) }
        return out
    }

    /// Cắt trước chữ thứ `i` thì tốt tới đâu.
    private static func score(_ s: [Character], _ i: Int) -> Int {
        let a = s[i - 1], b = s[i]
        if marks.contains(b) || b == " " || notFirst.contains(b) || isInNumber(s, i - 1) { return -100 }
        if marks.contains(a) { return 30 }
        if a == " " { return 25 }
        if (a.isLetter || a.isNumber) && (b.isLetter || b.isNumber) && ((code(a) < 0x3000 && code(b) < 0x3000) || (isKata(a) && isKata(b)) || (isHangul(a) && isHangul(b))) { return -60 }
        if isHira(a) && !isHira(b) {
            if a == "お" || a == "ご" { return -30 } // お嬢様
            return joins.contains(a) ? 15 : 10
        }
        if isHira(a), !goesOn.contains(b), ends.contains(where: { $0.count <= i && Array(s[(i - $0.count)..<i]) == $0 }) { return 18 }
        if code(a) < 0x3000, a.isNumber, isHan(b) { return -40 } // 2人
        return -20
    }

    // MARK: - Dòng nào nói lúc nào

    /// Trong một đoạn tiếng, chỗ nào có người nói: tới mỗi bước 20 ms đã có bao nhiêu bước là tiếng nói.
    struct Voice {
        fileprivate let sum: [Int]
        var ms: Int64 { Int64(sum[sum.count - 1]) * 20 }

        /// Nói xong `part` (0 tới 1) phần lời là lúc nào.
        fileprivate func until(_ part: Double) -> Int64 {
            let want = Int((part * Double(sum[sum.count - 1])).rounded())
            var i = 0
            while i < sum.count - 1, sum[i] < want { i += 1 }
            return Int64(i) * 20
        }

        /// Sau `part` phần lời thì nói tiếp từ lúc nào.
        fileprivate func after(_ part: Double) -> Int64 {
            let have = Int((part * Double(sum[sum.count - 1])).rounded())
            var i = 0
            while i < sum.count - 1, sum[i + 1] <= have { i += 1 }
            return Int64(i) * 20
        }
    }

    /// `sound` 16 kHz, câu nằm từ mẫu `from`, dài `said` mẫu. nil: không biết được gì.
    static func voice(_ sound: [Float], from: Int, said: Int) -> Voice? {
        let hop = 320, from = max(0, min(from, sound.count)), n = min(said, sound.count - from) / hop
        guard n >= 50 else { return nil }
        let loud = (0..<n).map { i -> Float in
            var sum: Float = 0
            for j in (from + i * hop)..<(from + (i + 1) * hop) { sum += sound[j] * sound[j] }
            return (sum / Float(hop)).squareRoot()
        }
        let order = loud.sorted(), low = order[n / 10], high = order[n * 95 / 100]
        guard high > 1e-5 else { return nil }
        let line = low + 0.12 * (high - low)
        var on = loud.map { $0 > line }, end = -1
        // Chỗ ngắt ngắn trong từ và giữa các từ vẫn tính là đang nói.
        for i in 0..<n where loud[i] > line {
            if end >= 0, i - end > 1, i - end <= 20 { for j in (end + 1)..<i { on[j] = true } }
            end = i
        }
        var sum = [0]
        for one in on { sum.append(sum[sum.count - 1] + (one ? 1 : 0)) }
        return sum[n] < 10 ? nil : Voice(sum: sum)
    }

    /// Giờ của từng dòng trong khoảng `from` tới `to`; không biết chỗ có tiếng nói thì chia theo số chữ.
    static func times(_ parts: [String], from: Int64, to: Int64, voice: Voice?) -> [(start: Int64, end: Int64)] {
        let total = max(1, parts.reduce(0) { $0 + $1.count })
        var out: [(start: Int64, end: Int64)] = [], at = from, gone = 0
        for (i, part) in parts.enumerated() {
            let before = Double(gone) / Double(total), isLast = i == parts.count - 1
            gone += part.count
            if let voice {
                out.append((i == 0 ? from : min(to, from + voice.after(before)), isLast ? to : min(to, from + voice.until(Double(gone) / Double(total)) + 300)))
            } else {
                let end = isLast ? to : at + (to - from) * Int64(part.count) / Int64(total)
                out.append((at, end))
                at = end
            }
        }
        for i in out.indices {
            if i > 0 { out[i].start = max(out[i].start, out[i - 1].start + 1) }
            out[i].end = max(out[i].end, out[i].start + 1)
        }
        for i in out.indices.dropLast() { out[i].end = min(out[i].end, out[i + 1].start) }
        return out
    }
}
