import Foundation

/// Dọn chữ máy nghe ra từ phim Nhật, Trung, Hàn. Cùng luật với `HeardText` của readerPM; ý tưởng từ dự án WhisperJAV (MIT).
enum HeardWords {
    static let key = "ai.skipSounds"
    static var skipsSounds: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    private static func pattern(_ text: String) -> NSRegularExpression? { try? NSRegularExpression(pattern: text) }

    private static let held = pattern(#"([\u3041-\u3096\u30A1-\u30FA\u554A])\1{2,}"#)
    private static let long = pattern(#"([ー〜～])\1+"#)
    private static let beat = pattern(#"([\u3041-\u3096\u30A1-\u30FA\u554A]{1,2}[っッ]?[、。，,!！…・\s]+)\1{2,}"#)
    private static let loop = pattern(#"([^\d\s、。，,.!?！？…・]{2,12}?[、。，,!！…・\s]*)\1{3,}"#)
    private static let sound = pattern("^(?:[はひふへほ]?(?:[あぁ]{1,}|[うぅ]{1,}|[おぉ]{1,}|[ぃ]{1,}|[ぇ]{1,}|い{3,}|え{3,})[んっ]{0,3}|[んっ]{1,}|[はふひ][っ]+|[はふひ]|啊+)$")
    private static let words: Set<String> = ["うん", "ううん", "ほう", "ほお", "おお", "おっ", "はう", "ふん", "ひあ", "へあ"]

    /// Âm kéo dài và cụm bị nghe lặp đi lặp lại: "ああああああ" thành "ああ". Chỉ cho chữ châu Á.
    static func tidy(_ text: String) -> String {
        guard text.unicodeScalars.contains(where: isAsian) else { return text }
        var t = text
        for (rule, new) in [(held, "$1$1"), (long, "$1"), (beat, "$1$1"), (loop, "$1$1")] {
            guard let rule else { continue }
            t = rule.stringByReplacingMatches(in: t, range: NSRange(t.startIndex..., in: t), withTemplate: new)
        }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Dòng chỉ có tiếng thở, tiếng rên, không có lời. Câu hỏi ("え？") là lời nói.
    static func isOnlySound(_ text: String) -> Bool {
        guard !text.contains("?"), !text.contains("？"), let sound else { return false }
        var any = false
        for part in text.split(whereSeparator: { !$0.isLetter && !$0.isNumber && !"ー〜～".contains($0) }) {
            let word = String(part.filter { !"ー〜～".contains($0) }).applyingTransform(.hiraganaToKatakana, reverse: true) ?? String(part)
            if word.isEmpty { continue }
            if words.contains(word) || sound.firstMatch(in: word, range: NSRange(word.startIndex..., in: word)) == nil { return false }
            any = true
        }
        return any
    }

    private static func isAsian(_ c: Unicode.Scalar) -> Bool {
        switch c.value {
        case 0x3000...0x30FF, 0x3130...0x318F, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xAC00...0xD7A3, 0x1100...0x11FF, 0xF900...0xFAFF, 0xFF01...0xFF9F: return true
        default: return false
        }
    }
}
