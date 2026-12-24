import Foundation

/// Phần của bộ lọc mà WebKit không tự làm được, giữ theo từng trang rồi đưa vào trang bằng script:
/// luật ẩn nâng cao, scriptlet, luật cho "trang.*", và luật ẩn cho khung nhúng (WebKit chỉ xét tên trang chính).
/// Theo `Proc` và `Generic` của `WebAdBlock.java`.
struct PageRules: Sendable {
    struct Found: Sendable {
        var css = ""
        var steps: [String] = []
        var calls: [[String]] = []
        /// Bộ lọc dặn tắt ẩn chung ở đây: cũng không tự nhận biết banner.
        var isQuiet = false
        var isEmpty: Bool { css.isEmpty && steps.isEmpty && !isQuiet }
    }

    private struct Rule {
        enum Kind {
            /// CSS thường; `frameOnly`: ở trang chính WebKit đã lo.
            case css(String, frameOnly: Bool)
            case steps
            case call([String])
        }
        let kind: Kind
        /// Chữ sau dấu "##", để so với ngoại lệ "#@#".
        let text: String
        let except: [String]
    }

    private var bySite: [String: [Rule]] = [:]
    private var spared: [String: Set<String>] = [:]
    private var never = Set<String>()
    private var quiet = Set<String>()
    /// Các dòng đã nhận, để cất xuống đĩa.
    private var lines: [String] = []
    /// Luật nâng cao và scriptlet dùng được, và số scriptlet app không có.
    private(set) var steps = 0
    private(set) var calls = 0
    private(set) var missing = 0

    var isEmpty: Bool { lines.isEmpty }
    var text: String { lines.joined(separator: "\n") }

    static func read(_ texts: [String]) async -> PageRules {
        var out = PageRules()
        for text in texts {
            for line in text.split(whereSeparator: \.isNewline) { out.offer(line.trimmingCharacters(in: .whitespaces)) }
        }
        return out
    }

    private mutating func offer(_ line: String) {
        guard let first = line.first, first != "!", first != "[" else { return }
        if first == "@" {
            if let host = Self.quietHost(line) {
                quiet.insert(host)
                lines.append(line)
            }
            return
        }
        guard let mark = line.firstIndex(of: "#") else { return }
        let head = line[..<mark], tail = line[mark...]
        guard !head.contains("/"), !head.contains(" ") else { return }

        for sign in ["#@#", "#@?#"] where tail.hasPrefix(sign) {
            let body = tail.dropFirst(sign.count).trimmingCharacters(in: .whitespaces)
            if body.isEmpty { return }
            let hosts = Self.hosts(head)
            if hosts.include.isEmpty { never.insert(body) }
            for host in hosts.include { spared[host, default: []].insert(body) }
            lines.append(line)
            return
        }
        let size = tail.hasPrefix("#?#") ? 3 : tail.hasPrefix("##") ? 2 : 0
        guard size > 0, !head.isEmpty else { return }
        let body = tail.dropFirst(size).trimmingCharacters(in: .whitespaces)
        let hosts = Self.hosts(head)
        guard !body.isEmpty, !body.hasPrefix("^"), !hosts.include.isEmpty else { return }

        let kind: Rule.Kind
        if body.hasPrefix("+js(") {
            guard body.hasSuffix(")") else { return }
            // "+js()" không tên chỉ có nghĩa ở ngoại lệ.
            guard let call = Scriptlets.parse(String(body.dropFirst(4).dropLast())) else {
                missing += 1
                return
            }
            kind = .call(call)
            calls += 1
        } else if body.contains("{") {
            return
        } else if FilterConverter.isPlain(body) {
            kind = .css(body + "{display:none!important}", frameOnly: size == 2 && body.utf8.allSatisfy { $0 < 127 })
        } else if let style = Self.style(body) {
            kind = .css(style, frameOnly: false)
            steps += 1
        } else {
            kind = .steps
            steps += 1
        }
        let rule = Rule(kind: kind, text: body, except: hosts.exclude)
        for host in hosts.include { bySite[host, default: []].append(rule) }
        lines.append(line)
    }

    /// Luật cho một máy chủ. `isFrame`: khung nhúng trong trang khác.
    func found(_ host: String, isFrame: Bool) -> Found {
        var out = Found()
        let chain = Self.chain(host)
        guard !chain.isEmpty else { return out }
        out.isQuiet = chain.contains { quiet.contains($0) }
        var skip = never
        for name in chain { if let more = spared[name] { skip.formUnion(more) } }
        let noCalls = skip.contains("+js()")
        let wild = Self.wild(host)
        var seen = Set<String>()
        for name in chain + wild {
            for rule in bySite[name] ?? [] {
                guard !skip.contains(rule.text), !rule.except.contains(where: { chain.contains($0) || wild.contains($0) }),
                      seen.insert(rule.text).inserted else { continue }
                switch rule.kind {
                case let .css(css, frameOnly):
                    if isFrame || !frameOnly || name.hasSuffix(".*") { out.css += css + "\n" }
                case .steps:
                    if out.steps.count < 300 { out.steps.append(rule.text) }
                case let .call(call):
                    if !noCalls { out.calls.append(call) }
                }
            }
        }
        return out
    }

    // MARK: - Phụ

    /// "a.b.trang.com", "b.trang.com", "trang.com".
    static func chain(_ host: String) -> [String] {
        var parts = host.lowercased().split(separator: ".")
        guard parts.count > 1 else { return host.isEmpty ? [] : [host.lowercased()] }
        var out: [String] = []
        while parts.count > 1 {
            out.append(parts.joined(separator: "."))
            parts.removeFirst()
        }
        return out
    }

    /// "www.trang.co.uk" thành "www.trang.co.*", "trang.co.*", "www.trang.*", "trang.*"…
    private static func wild(_ host: String) -> [String] {
        let parts = host.lowercased().split(separator: ".").map(String.init)
        guard parts.count > 1 else { return [] }
        var out: [String] = []
        for cut in 1...min(2, parts.count - 1) {
            let left = Array(parts.dropLast(cut))
            for start in left.indices { out.append(left[start...].joined(separator: ".") + ".*") }
        }
        return out
    }

    private static func hosts(_ text: Substring) -> (include: [String], exclude: [String]) {
        var include: [String] = [], exclude: [String] = []
        for item in text.split(separator: ",") {
            let name = item.trimmingCharacters(in: .whitespaces).lowercased()
            if name.hasPrefix("~") { exclude.append(String(name.dropFirst())) } else if !name.isEmpty, name != "*" { include.append(name) }
        }
        return (include, exclude)
    }

    /// "@@||trang.com^$generichide" ra "trang.com".
    private static func quietHost(_ line: String) -> String? {
        guard line.hasPrefix("@@||"), let mark = line.lastIndex(of: "$") else { return nil }
        let options = line[line.index(after: mark)...].split(separator: ",")
        guard options.contains(where: { ["generichide", "ghide", "elemhide", "ehide"].contains($0) }) else { return nil }
        let host = line[line.index(line.startIndex, offsetBy: 4)..<mark].prefix { !"^/:*|".contains($0) }
        return host.isEmpty ? nil : host.lowercased()
    }

    /// "div.x:style(color: red)" làm được bằng CSS thường.
    private static func style(_ text: String) -> String? {
        guard text.hasSuffix(")"), let mark = text.range(of: ":style(") else { return nil }
        let selector = String(text[..<mark.lowerBound]), rule = String(text[mark.upperBound...].dropLast())
        let low = rule.lowercased()
        guard !selector.isEmpty, FilterConverter.isPlain(selector),
              !["url(", "\\", "{", "}", "expression", "@import", "</", ":style("].contains(where: { low.contains($0) }) else { return nil }
        return selector + "{" + rule + "}"
    }

    /// Đưa dữ liệu vào script: chuỗi JSON cũng là JavaScript hợp lệ.
    static func json(_ value: Any) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: .fragmentsAllowed) else { return "null" }
        return String(decoding: data, as: UTF8.self)
    }
}
