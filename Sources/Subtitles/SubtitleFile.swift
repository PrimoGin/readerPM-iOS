import Foundation
import NaturalLanguage

/// Một câu phụ đề; thời gian tính bằng mili giây.
struct Cue: Hashable, Sendable {
    let start: Int64
    let end: Int64
    let text: String
    /// Bản dịch có sẵn, khi PikPak vừa nghe vừa dịch.
    var vi: String?
}

/// Đọc file SRT, WebVTT, ASS/SSA. Chuyển từ `SubFile.java`.
enum SubtitleFile {
    static let maxBytes = 8 * 1024 * 1024

    /// Các câu theo thứ tự thời gian và mã tiếng ("vi", "en", "zh", "ja", "ko"...). Chạy ngoài luồng chính.
    static func read(_ data: Data) async -> (cues: [Cue], language: String) {
        let cues = parse(decode(data))
        return (cues, language(of: cues))
    }

    static func language(of cues: [Cue]) -> String {
        let sample = cues.prefix(200).map(\.text).joined(separator: "\n")
        guard let found = NLLanguageRecognizer.dominantLanguage(for: sample) else { return "" }
        return String(found.rawValue.prefix(2)) // "zh-Hans" và "zh-Hant" đều là "zh"
    }

    /// UTF-8, UTF-16 có hay không có dấu đầu file, bảng mã cũ của Nhật và Việt; còn lại để hệ thống đoán, bí quá thì GB18030.
    static func decode(_ d: Data) -> String {
        if d.starts(with: [0xEF, 0xBB, 0xBF]) { return String(decoding: d.dropFirst(3), as: UTF8.self) }
        let even = Data(d.prefix(d.count / 2 * 2)) // tải thiếu một byte cuối thì vẫn đọc được
        if d.starts(with: [0xFF, 0xFE]) || d.starts(with: [0xFE, 0xFF]),
           let s = String(data: even, encoding: .utf16) { return s }
        // Số và giờ là chữ thường, nên trong UTF-16 cứ hai byte lại có một byte 0.
        var zeros = (first: 0, second: 0)
        for (i, byte) in d.enumerated() where byte == 0 { if i % 2 == 0 { zeros.first += 1 } else { zeros.second += 1 } }
        if zeros.second > d.count / 10, zeros.second > zeros.first * 4, let s = String(data: even, encoding: .utf16LittleEndian) { return s }
        if zeros.first > d.count / 10, zeros.first > zeros.second * 4, let s = String(data: even, encoding: .utf16BigEndian) { return s }

        if let s = String(data: d, encoding: .utf8) { return s }
        let loose = String(decoding: d, as: UTF8.self)
        let bad = count(loose, 0xFFFD...0xFFFD)
        if bad * 50 < count(loose, 0x80...0x10FFFF) { return loose } // hỏng vài chữ thì vẫn là UTF-8
        for code in [String.Encoding.shiftJIS, .japaneseEUC] {
            if let s = String(data: d, encoding: code), hasKana(s) { return s }
        }
        // Chữ đ và ư của Windows tiếng Việt nằm ở các byte này; tiếng Tây không có đủ cả hai.
        if isOneByte(d), d.contains(where: { $0 == 0xF0 || $0 == 0xD0 }), d.contains(where: { $0 == 0xFD || $0 == 0xDD }) {
            let old = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.windowsVietnamese.rawValue))
            if let s = String(data: d, encoding: String.Encoding(rawValue: old)) { return s.precomposedStringWithCanonicalMapping }
        }
        var guess: NSString?
        let used = NSString.stringEncoding(for: d, encodingOptions: [.allowLossyKey: false],
                                           convertedString: &guess, usedLossyConversion: nil)
        if used != 0, let guess { return guess as String }
        let gb = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
        return String(data: d, encoding: String.Encoding(rawValue: gb)) ?? String(decoding: d, as: UTF8.self)
    }

    private static func count(_ s: String, _ range: ClosedRange<UInt32>) -> Int { s.unicodeScalars.reduce(0) { $0 + (range.contains($1.value) ? 1 : 0) } }

    /// Đọc đúng bảng mã Nhật thì có nhiều hiragana.
    private static func hasKana(_ s: String) -> Bool {
        let all = count(s, 0x80...0x10FFFF)
        return all > 0 && count(s, 0x3041...0x3096) * 5 >= all
    }

    /// Mỗi chữ một byte (dấu rải rác giữa chữ thường), không phải hai byte như tiếng Trung.
    private static func isOneByte(_ d: Data) -> Bool {
        var high = 0, plain = 0, runs = 0, odd = 0, run = 0
        for byte in d + [0] {
            if byte >= 0x80 {
                high += 1
                run += 1
                continue
            }
            if run > 0 {
                runs += 1
                if run % 2 == 1 { odd += 1 }
                run = 0
            }
            if (0x41...0x5A).contains(byte) || (0x61...0x7A).contains(byte) { plain += 1 }
        }
        return runs > 0 && odd * 10 >= runs * 3 && high * 100 < (high + plain) * 45
    }

    static func parse(_ text: String) -> [Cue] {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        let isASS = text.contains("[Events]") && text.contains("Dialogue:")
        return (isASS ? parseASS(lines) : parseSRT(lines)).sorted { $0.start < $1.start }
    }

    private static func times(_ line: String) -> (Int64, Int64)? {
        guard line.contains("-->") else { return nil }
        let pattern = #/((?:\d+:)?\d{1,2}:\d{1,2}[,.]\d{1,3})\s*-->\s*((?:\d+:)?\d{1,2}:\d{1,2}[,.]\d{1,3})/#
        guard let m = line.firstMatch(of: pattern), let a = time(m.1), let b = time(m.2) else { return nil }
        return (a, b)
    }

    private static func parseSRT(_ lines: [String]) -> [Cue] {
        var out: [Cue] = []
        var i = 0
        while i < lines.count {
            guard let (start, end) = times(lines[i]) else {
                i += 1
                continue
            }
            func isNumber(_ line: String) -> Bool { !line.isEmpty && line.allSatisfy { $0.isASCII && $0.isNumber } }
            let isNumbered = i > 0 && isNumber(lines[i - 1].trimmingCharacters(in: .whitespaces))
            var body: [String] = []
            i += 1
            while i < lines.count {
                let line = lines[i].trimmingCharacters(in: .whitespaces)
                if line.isEmpty { break }
                if times(line) != nil {
                    // Thiếu dòng trống: dòng số ngay trên giờ là số thứ tự của câu sau, không phải lời.
                    if isNumbered, let last = body.last, isNumber(last) { body.removeLast() }
                    break
                }
                body.append(line)
                i += 1
            }
            add(start, end, body.joined(separator: "\n"), to: &out)
        }
        return out
    }

    private static func parseASS(_ lines: [String]) -> [Cue] {
        var out: [Cue] = []
        var startAt = 1, endAt = 2, textAt = 9, count = 10
        var inEvents = false
        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") {
                inEvents = line.lowercased() == "[events]"
            } else if inEvents, line.lowercased().hasPrefix("format:") {
                let names = line.dropFirst(7).split(separator: ",").map {
                    $0.trimmingCharacters(in: .whitespaces).lowercased()
                }
                count = names.count
                startAt = names.firstIndex(of: "start") ?? startAt
                endAt = names.firstIndex(of: "end") ?? endAt
                textAt = names.firstIndex(of: "text") ?? textAt
            } else if inEvents, line.lowercased().hasPrefix("dialogue:") {
                let parts = line.dropFirst(9)
                    .split(separator: ",", maxSplits: max(0, count - 1), omittingEmptySubsequences: false)
                guard parts.count > max(textAt, startAt, endAt),
                      let start = time(parts[startAt]), let end = time(parts[endAt]) else { continue }
                let text = words(parts[textAt])
                    .replacingOccurrences(of: "\\N", with: "\n")
                    .replacingOccurrences(of: "\\n", with: "\n")
                    .replacingOccurrences(of: "\\h", with: " ")
                add(start, end, text, to: &out)
            }
        }
        // ASS hay chép một câu hai lần (biển hiệu, hiệu ứng): giữ một.
        var seen = Set<Cue>()
        return out.filter { seen.insert($0).inserted }
    }

    /// Lời của một dòng ASS: bỏ các lệnh `{…}`, bỏ cả phần giữa `{\p1}` và `{\p0}` vì đó là hình vẽ.
    private static func words(_ line: Substring) -> String {
        var out = "", draws = false, rest = line
        while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
            if !draws { out += rest[..<open] }
            for m in rest[open..<close].matches(of: #/\\p(\d+)/#) { draws = m.1.contains { $0 != "0" } }
            rest = rest[rest.index(after: close)...]
        }
        return draws ? out : out + rest
    }

    /// Ký hiệu HTML thành chữ: `&quot;`, `&#39;`, `&#x2019;`…; `&amp;` đổi sau cùng.
    private static func entities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var out = text.replacing(#/&#(?:(\d{1,7})|[xX]([0-9a-fA-F]{1,6}));/#) { m -> String in
            let code = m.1.flatMap { UInt32($0) } ?? m.2.flatMap { UInt32($0, radix: 16) }
            return code.flatMap { Unicode.Scalar($0) }.map { String(Character($0)) } ?? ""
        }
        for (mark, letter) in [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"), ("&amp;", "&")] {
            out = out.replacingOccurrences(of: mark, with: letter)
        }
        return out
    }

    private static func add(_ start: Int64, _ end: Int64, _ text: String, to out: inout [Cue]) {
        let clean = entities(text.replacing(#/<[^>]{0,200}>/#, with: "").replacing(#/\{\\[^}]*\}/#, with: ""))
            .split(separator: "\n")
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        if end > start && !clean.isEmpty { out.append(Cue(start: start, end: end, text: clean)) }
    }

    /// "01:02:03,456", "02:03.456", "0:02:03.45" ra mili giây.
    static func time(_ text: some StringProtocol) -> Int64? {
        let parts = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
            .split(separator: ":").map(String.init)
        guard let last = parts.last, let seconds = Double(last) else { return nil }
        let minutes = parts.count >= 2 ? Int64(parts[parts.count - 2]) ?? 0 : 0
        let hours = parts.count >= 3 ? Int64(parts[parts.count - 3]) ?? 0 : 0
        return (hours * 60 + minutes) * 60_000 + Int64((seconds * 1000).rounded())
    }
}

/// Đoán file phụ đề nào thuộc về phim nào, và là tiếng gì, chỉ nhìn tên.
enum SubtitleMatch {
    /// `near`: hai file nằm cùng thư mục, nên tên chỉ có số tập ("Tập 1", "01") hay tên phim viết khác nhau vẫn nhận.
    static func belongs(_ subtitle: String, to video: String, near: Bool = false) -> Bool {
        let sub = base(subtitle), film = base(video)
        guard near || !isVague(film) else { return false }
        if sub.hasPrefix(film) {
            // "Tập 1" không được nhận "Tập 10.srt"
            guard let next = sub.dropFirst(film.count).first else { return true }
            return !next.isLetter && !next.isNumber
        }
        if let a = episode(sub), let b = episode(film) { return a == b && (near || isSameShow(sub, film)) }
        return false
    }

    /// Số nhỏ là nên bật trước: tiếng Việt, không ghi tiếng, tiếng Anh, tiếng khác.
    static func rank(_ subtitle: String) -> Int {
        let plain = base(subtitle).folding(options: .diacriticInsensitive, locale: nil)
        let words = Set(plain.split { !$0.isLetter && !$0.isNumber }.suffix(4).map(String.init))
        if !words.isDisjoint(with: ["vi", "vie", "vn", "viet", "vietnamese", "vietsub"]) { return 0 }
        if !words.isDisjoint(with: ["en", "eng", "english"]) { return 2 }
        let others: Set<String> = ["zh", "chi", "zho", "chs", "cht", "sc", "tc", "ja", "jpn", "jp", "ko", "kor", "kr",
                                   "fr", "fre", "es", "spa", "de", "ger", "ru", "rus", "th", "tha", "id", "ind"]
        return words.isDisjoint(with: others) ? 1 : 3
    }

    private static func base(_ name: String) -> String {
        (name as NSString).deletingPathExtension.lowercased()
    }

    private static func words(_ text: some StringProtocol) -> [String] {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private static func isYear(_ word: String) -> Bool { word.wholeMatch(of: #/(?:19|20)\d\d/#) != nil }

    /// Tên chỉ có số tập, phim nào cũng có thể mang: "Tập 1", "01", "S01E02 1080p".
    static func isVague(_ name: String) -> Bool {
        let all = words(name)
        let rest = all.filter {
            $0.wholeMatch(of: #/(?:tap|ep|e|episode|phan|part|pt|season|mua|s|video|movie|film|phim|disc|cd|dvd|vol|clip)?\d{0,3}|s\d{1,2}e\d{1,3}|第?\d{1,3}[話话集回화]|\d{3,4}p/#) == nil
        }
        return rest.allSatisfy(isYear) && !(all.count == 1 && rest.count == 1)
    }

    /// Phần đứng trước SxxExx có cùng một tên phim không; bỏ tên nhóm trong ngoặc vuông, bỏ năm.
    private static func isSameShow(_ a: String, _ b: String) -> Bool {
        func show(_ name: String) -> [String] {
            let clean = name.replacing(#/\[[^\]]*\]/#, with: " ")
            guard let mark = clean.firstMatch(of: #/s\d{1,2}[ ._]?e\d{1,3}/#) else { return [] }
            let all = words(clean[..<mark.range.lowerBound]), rest = all.filter { !isYear($0) && $0 != "the" }
            return rest.isEmpty ? all : rest
        }
        let one = show(a)
        return !one.isEmpty && one == show(b)
    }

    private static func episode(_ name: String) -> [Int]? {
        guard let m = name.firstMatch(of: #/s(\d{1,2})[ ._]?e(\d{1,3})/#), let s = Int(m.1), let e = Int(m.2) else {
            return nil
        }
        return [s, e]
    }
}
