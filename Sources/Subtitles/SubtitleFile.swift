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

    /// UTF-8, UTF-16 có dấu đầu file; còn lại để hệ thống đoán bảng mã cũ, bí quá thì GB18030.
    static func decode(_ d: Data) -> String {
        if d.starts(with: [0xEF, 0xBB, 0xBF]) { return String(decoding: d.dropFirst(3), as: UTF8.self) }
        if d.starts(with: [0xFF, 0xFE]) || d.starts(with: [0xFE, 0xFF]),
           let s = String(data: d, encoding: .utf16) { return s }
        if let s = String(data: d, encoding: .utf8) { return s }
        var guess: NSString?
        let used = NSString.stringEncoding(for: d, encodingOptions: [.allowLossyKey: false],
                                           convertedString: &guess, usedLossyConversion: nil)
        if used != 0, let guess { return guess as String }
        let gb = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
        return String(data: d, encoding: String.Encoding(rawValue: gb)) ?? String(decoding: d, as: UTF8.self)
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
            var body: [String] = []
            i += 1
            while i < lines.count {
                let line = lines[i].trimmingCharacters(in: .whitespaces)
                if line.isEmpty || times(line) != nil { break }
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
                let text = parts[textAt].replacing(#/\{[^}]*\}/#, with: "")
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

    private static func add(_ start: Int64, _ end: Int64, _ text: String, to out: inout [Cue]) {
        let clean = text
            .replacing(#/<[^>]{0,200}>/#, with: "")
            .replacing(#/\{\\[^}]*\}/#, with: "")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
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
