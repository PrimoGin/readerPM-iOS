import Foundation

/// Danh sách uBlock chia thành nhiều file con (`!#include`) và có đoạn chỉ dành cho một loại trình duyệt (`!#if … !#else … !#endif`).
/// Ghép lại thành một danh sách trọn, bỏ các đoạn không dành cho iPhone.
enum FilterIncludes {
    private static let ours: Set<String> = ["ext_ublock", "env_mobile", "env_safari", "cap_user_stylesheet"]

    private enum Part {
        case text(String)
        case file(URL)
    }

    static func expand(_ text: String, from base: URL, depth: Int = 0, load: @escaping @Sendable (URL) async -> String?) async -> String {
        guard text.contains("!#") else { return text }
        let parts = split(text, base)
        let files = parts.enumerated().compactMap { i, part -> (Int, URL)? in if case let .file(url) = part { return (i, url) } else { return nil } }
        guard !files.isEmpty else { return parts.map { if case let .text(s) = $0 { return s } else { return "" } }.joined(separator: "\n") }
        var got: [Int: String] = [:]
        if depth < 2 {
            await withTaskGroup(of: (Int, String?).self) { group in
                for (i, url) in files {
                    group.addTask {
                        guard let inner = await load(url) else { return (i, nil) }
                        return (i, await expand(inner, from: url, depth: depth + 1, load: load))
                    }
                }
                for await (i, inner) in group { got[i] = inner }
            }
        }
        return parts.enumerated().map { i, part in if case let .text(s) = part { return s } else { return got[i] ?? "" } }.joined(separator: "\n")
    }

    private static func split(_ text: String, _ base: URL) -> [Part] {
        var parts: [Part] = [], now: [Substring] = []
        /// Mỗi tầng `!#if`: tầng ngoài có được giữ không, và điều kiện của tầng này.
        var stack: [(outer: Bool, holds: Bool)] = [], keeps = true
        func close() {
            if !now.isEmpty { parts.append(.text(now.joined(separator: "\n"))) }
            now = []
        }
        for line in text.split(whereSeparator: \.isNewline) {
            guard line.hasPrefix("!#") else {
                if keeps { now.append(line) }
                continue
            }
            if line.hasPrefix("!#if ") {
                let holds = fits(line.dropFirst(5))
                stack.append((keeps, holds))
                keeps = keeps && holds
            } else if line.hasPrefix("!#else"), let top = stack.last {
                keeps = top.outer && !top.holds
            } else if line.hasPrefix("!#endif"), let top = stack.popLast() {
                keeps = top.outer
            } else if keeps, line.hasPrefix("!#include ") {
                let name = line.dropFirst(10).trimmingCharacters(in: .whitespaces)
                // Chỉ nhận file nằm cùng chỗ với danh sách gốc.
                guard !name.isEmpty, !name.contains(".."), !name.contains(":"), !name.hasPrefix("/"),
                      let url = URL(string: name, relativeTo: base)?.absoluteURL, url.host == base.host else { continue }
                close()
                parts.append(.file(url))
            }
        }
        close()
        return parts
    }

    /// "env_mobile && !env_firefox || ext_ublock"
    static func fits(_ rule: some StringProtocol) -> Bool {
        String(rule).components(separatedBy: "||").contains { side in
            side.components(separatedBy: "&&").allSatisfy { raw in
                var word = raw.filter { !$0.isWhitespace && $0 != "(" && $0 != ")" }, wants = true
                while word.hasPrefix("!") {
                    word.removeFirst()
                    wants.toggle()
                }
                return ours.contains(word) == wants
            }
        }
    }
}
