import Foundation

/// Đổi bộ lọc kiểu EasyList/uBlock sang định dạng chặn nội dung của WebKit. Bản nháp Python đã thử trên danh sách thật.
/// Những gì WebKit không có thì bỏ qua: scriptlet và `:has-text`… do `PageRules` lo; `$redirect-rule`, `$csp`, quy tắc regex thì chưa làm.
enum FilterConverter {
    struct Output: Sendable {
        /// Mỗi phần tử là một quy tắc dạng JSON.
        var block: [String] = []
        var hide: [String] = []
        /// Ẩn trên mọi trang, để riêng vì có trang chỉ được miễn phần này.
        var generic: [String] = []
        /// Trang được miễn luật ẩn: của riêng trang (`$specifichide`), của mọi trang (`$generichide`), `$elemhide` là cả hai.
        var allowHide: [String] = []
        var allowGeneric: [String] = []
        /// Ngoại lệ: phải đứng cuối trong từng danh sách mới có tác dụng.
        var allow: [String] = []
    }

    private static let types: [String: String] = [
        "script": "script", "image": "image", "stylesheet": "style-sheet", "css": "style-sheet", "font": "font",
        "media": "media", "xmlhttprequest": "fetch", "xhr": "fetch", "websocket": "websocket", "ping": "ping",
        "beacon": "ping", "other": "other", "object": "other",
    ]
    /// Mọi loại trừ "document": quy tắc quảng cáo thường không được chặn cả trang.
    private static let allTypes = [
        "script", "image", "style-sheet", "font", "media", "fetch", "websocket", "ping", "other", "svg-document",
    ]
    private static let unsupportedSelectors = [
        ":has-text", ":upward", ":xpath", ":matches-", ":remove", ":style(", ":min-text", ":watch-attr",
        ":nth-ancestor", ":-abp-", ":others", ":if(", ":if-not(", ":contains(", ":shadow(", "{",
    ]

    /// Chỉ gồm CSS trình duyệt hiểu được, không có phần mở rộng của uBlock.
    static func isPlain(_ selector: String) -> Bool { !unsupportedSelectors.contains { selector.contains($0) } && !nestsHas(selector) }

    /// ":has(… :has(…))": WebKit không nhận, mà một mục như vậy làm mất cả nhóm quy tắc gộp chung.
    private static func nestsHas(_ selector: String) -> Bool {
        let parts = selector.components(separatedBy: ":has(")
        guard parts.count > 2 else { return false }
        var open = 1
        for part in parts.dropFirst().dropLast() {
            for c in part { if c == "(" { open += 1 } else if c == ")" { open -= 1 } }
            if open > 0 { return true }
            open = 1
        }
        return false
    }

    static func convert(_ texts: [String]) async -> Output {
        var out = Output()
        var unhide: [String: Unhide] = [:]
        var generic: [String] = []
        let lines = texts.flatMap { $0.split(whereSeparator: \.isNewline) }

        for line in lines where line.contains("#@#") {
            guard let mark = line.range(of: "#@#") else { continue }
            let found = domains(line[..<mark.lowerBound].split(separator: ","))
            // Không ghi trang nào thì gỡ luật ẩn đó khỏi mọi trang.
            let all = line[..<mark.lowerBound].allSatisfy(\.isWhitespace)
            var one = unhide[String(line[mark.upperBound...])] ?? Unhide()
            one.sites += found.include
            one.everywhere = one.everywhere || all
            unhide[String(line[mark.upperBound...])] = one
        }

        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard let first = line.first, first != "!", first != "[", !line.hasPrefix("# "), !line.contains("#@#") else {
                continue
            }
            if let mark = line.range(of: "##"), !line[..<mark.lowerBound].contains("/") {
                hide(line[..<mark.lowerBound], String(line[mark.upperBound...]), unhide, &generic, &out)
            } else if line.contains("#?#") || line.contains("#$#") || line.contains("#%#") || line.contains("#$?#") {
                continue
            } else {
                network(line, &out)
            }
        }
        // Gộp các mục ẩn dùng cho mọi trang, 40 mục một quy tắc cho nhẹ.
        for start in stride(from: 0, to: generic.count, by: 40) {
            let group = generic[start..<min(start + 40, generic.count)].joined(separator: ", ")
            append(["url-filter": ".*"], "css-display-none", selector: group, to: &out.generic)
        }
        return out
    }

    // MARK: - Ẩn phần tử

    private struct Unhide {
        var sites: [String] = []
        var everywhere = false
    }

    /// `site` là `other`, hoặc là máy con của nó. Tên miền viết kiểu "*trang.com".
    private static func isWithin(_ site: String, _ other: String) -> Bool { site == other || site.hasSuffix("." + other.dropFirst()) }

    private static func hide(_ sites: Substring, _ selector: String, _ unhide: [String: Unhide],
                             _ generic: inout [String], _ out: inout Output) {
        guard !selector.isEmpty, !selector.hasPrefix("+js"), !selector.hasPrefix("^"), !selector.hasPrefix("script:"),
              selector.utf8.allSatisfy({ $0 < 127 }),
              isPlain(selector) else { return }
        let found = domains(sites.split(separator: ",")), undo = unhide[selector] ?? Unhide()
        if undo.everywhere { return }
        if !found.include.isEmpty {
            // WebKit không cho ghi cùng lúc trang được áp và trang được miễn. Trang nào dính ngoại lệ thì thôi không ẩn, còn hơn ẩn nhầm.
            let cut = found.exclude + undo.sites
            let include = found.include.filter { site in !cut.contains { isWithin($0, site) || isWithin(site, $0) } }
            guard !include.isEmpty else { return }
            append(["url-filter": ".*", "if-domain": include], "css-display-none", selector: selector, to: &out.hide)
            return
        }
        // Chỉ ghi tên miền kiểu "trang.*" mà WebKit không hiểu: bỏ, đừng áp cho mọi trang.
        if !sites.isEmpty && (found.skipped || found.exclude.isEmpty) { return }
        let except = found.exclude + undo.sites
        if except.isEmpty {
            generic.append(selector)
        } else {
            append(["url-filter": ".*", "unless-domain": except], "css-display-none", selector: selector, to: &out.hide)
        }
    }

    // MARK: - Chặn tải

    private static func network(_ text: String, _ out: inout Output) {
        var line = Substring(text)
        if isHost(line) {
            line = Substring("||" + line + "^")
        } else if line.hasPrefix("127.0.0.1 ") || line.hasPrefix("0.0.0.0 ") {
            guard let host = line.split(separator: " ").dropFirst().first, isHost(host) else { return }
            line = Substring("||" + host + "^")
        }
        let allows = line.hasPrefix("@@")
        if allows { line = line.dropFirst(2) }

        var options: [Substring] = []
        if let mark = line.lastIndex(of: "$"), line.last != "/" {
            let tail = line[line.index(after: mark)...]
            if !tail.isEmpty && tail.utf8.allSatisfy(isOptionByte) {
                options = tail.split(separator: ",")
                line = line[..<mark]
            }
        }

        var trigger: JSONMap = [:]
        var only = Set<String>()
        var except = Set<String>()
        var frames = false
        var unhides = (own: false, generic: false)
        for option in options {
            let negated = option.hasPrefix("~")
            let pair = (negated ? option.dropFirst() : option).split(separator: "=", maxSplits: 1)
            guard let name = pair.first.map(String.init) else { continue }
            switch name {
            case "third-party", "3p": trigger["load-type"] = [negated ? "first-party" : "third-party"]
            case "first-party", "1p": trigger["load-type"] = [negated ? "third-party" : "first-party"]
            case "domain", "from":
                let found = domains(pair.count > 1 ? pair[1].split(separator: "|") : [])
                if !found.include.isEmpty {
                    trigger["if-domain"] = found.include
                } else if !found.exclude.isEmpty && !found.skipped {
                    trigger["unless-domain"] = found.exclude
                } else {
                    return
                }
            case "subdocument", "frame": if !negated { frames = true }
            case "important", "match-case": break
            case "generichide" where allows, "ghide" where allows: unhides.generic = true
            case "specifichide" where allows, "shide" where allows: unhides.own = true
            case "elemhide" where allows, "ehide" where allows: unhides = (true, true)
            case "redirect" where !allows: break
            case "document" where allows, "doc" where allows: only.insert("document")
            default:
                guard let type = types[name] else { return }
                if negated { except.insert(type) } else { only.insert(type) }
            }
        }

        guard let (filter, isWholeHost) = pattern(line) else { return }
        trigger["url-filter"] = filter
        if unhides.own || unhides.generic {
            var page = trigger
            page["resource-type"] = ["document"]
            if unhides.own { append(page, "ignore-previous-rules", to: &out.allowHide) }
            if unhides.generic { append(page, "ignore-previous-rules", to: &out.allowGeneric) }
            if only.isEmpty && except.isEmpty && !frames { return }
        }
        let action = allows ? "ignore-previous-rules" : "block"
        func add(_ trigger: JSONMap) {
            if allows { append(trigger, action, to: &out.allow) } else { append(trigger, action, to: &out.block) }
        }
        if isWholeHost && options.isEmpty {
            add(trigger) // máy chủ chỉ để quảng cáo: chặn luôn cả khi trang nhảy sang đó
        } else if !only.isEmpty || !except.isEmpty || !frames {
            var typed = trigger
            typed["resource-type"] = only.isEmpty ? allTypes.filter { !except.contains($0) } : only.sorted()
            add(typed)
        }
        if frames {
            var framed = trigger
            framed["resource-type"] = ["document"]
            framed["load-context"] = ["child-frame"]
            add(framed)
        }
    }

    /// "||quangcao.com^" thành biểu thức WebKit hiểu; `nil` nếu quá rộng hoặc không đổi được.
    static func pattern(_ text: Substring) -> (filter: String, isWholeHost: Bool)? {
        var p = text
        if p.count > 1 && p.hasPrefix("/") && p.hasSuffix("/") { return nil }
        guard p.utf8.allSatisfy({ $0 > 32 && $0 < 127 && $0 != 123 && $0 != 125 }) else { return nil }
        let host = p.hasPrefix("||")
        let start = !host && p.hasPrefix("|")
        if host { p = p.dropFirst(2) } else if start { p = p.dropFirst() }
        let end = p.hasSuffix("|")
        if end { p = p.dropLast() }
        if !host { while p.hasPrefix("*") { p = p.dropFirst() } }
        while p.hasSuffix("*") { p = p.dropLast() }
        guard p.filter({ $0 != "^" && $0 != "*" }).count >= 4, p.filter({ $0 == "*" }).count <= 2 else { return nil }

        let bare = p.hasSuffix("^") ? p.dropLast() : p
        let whole = host && isHost(bare, needsLetterEnd: false)
        var filter = host ? #"^[^:]+://([^/]+\.)?"# : start ? "^" : ""
        if whole {
            filter += escape(bare) + (p.hasSuffix("^") ? "[:/]" : "")
        } else {
            for c in p {
                switch c {
                case "*": filter += ".*"
                case "^": filter += "[^a-zA-Z0-9_.%-]"
                default: filter += escape(Substring(String(c)))
                }
            }
        }
        return (filter + (end ? "$" : ""), whole)
    }

    // MARK: - Phụ

    private static func escape(_ text: Substring) -> String {
        var out = ""
        for c in text {
            if #".+?$|(){}[]\^"#.contains(c) { out.append("\\") }
            out.append(c)
        }
        return out
    }

    private static func isOptionByte(_ b: UInt8) -> Bool {
        switch b {
        case 48...57, 65...90, 97...122: return true
        default: return "~_-,=|.*:/+".utf8.contains(b)
        }
    }

    private static func isHost(_ text: Substring, needsLetterEnd: Bool = true) -> Bool {
        guard text.contains("."), let last = text.split(separator: ".").last, last.count >= 2 else { return false }
        if needsLetterEnd && !last.utf8.allSatisfy({ (97...122).contains($0) }) { return false }
        return text.utf8.allSatisfy { b in
            (48...57).contains(b) || (97...122).contains(b) || (65...90).contains(b) || b == 45 || b == 46
        }
    }

    private static func domains(_ items: [Substring]) -> (include: [String], exclude: [String], skipped: Bool) {
        var include: [String] = [], exclude: [String] = []
        var skipped = false
        for item in items {
            let negated = item.hasPrefix("~")
            let name = (negated ? item.dropFirst() : item).trimmingCharacters(in: .whitespaces).lowercased()
            if name.isEmpty { continue }
            let clean = !name.hasSuffix(".*") && name.utf8.allSatisfy { b in
                (48...57).contains(b) || (97...122).contains(b) || b == 45 || b == 46
            }
            if !clean {
                if !negated { skipped = true }
            } else if negated {
                exclude.append("*" + name)
            } else {
                include.append("*" + name)
            }
        }
        return (include, exclude, skipped)
    }

    private static func append(_ trigger: JSONMap, _ type: String, selector: String? = nil, to list: inout [String]) {
        var action: JSONMap = ["type": type]
        if let selector { action["selector"] = selector }
        let rule: JSONMap = ["trigger": trigger, "action": action]
        guard let data = try? JSONSerialization.data(withJSONObject: rule) else { return }
        list.append(String(decoding: data, as: UTF8.self))
    }
}
