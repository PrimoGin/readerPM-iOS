import Foundation
import Observation

struct WebPage: Codable, Hashable, Identifiable {
    let url: String
    var title: String
    var date = Date()

    var id: String { url }
    var host: String { WebAddress.host(url) }
    var name: String { title.isEmpty ? host : title }
}

/// Trang đã ghim và lịch sử.
@MainActor
@Observable
final class BrowserStore {
    private(set) var pins: [WebPage]
    private(set) var history: [WebPage]

    private static let limit = 500

    init() {
        pins = Self.load("browser.pins")
        history = Self.load("browser.history")
    }

    func isPinned(_ url: String) -> Bool { pins.contains { $0.url == url } }

    func togglePin(_ url: String, title: String) {
        if isPinned(url) { pins.removeAll { $0.url == url } } else { pins.append(WebPage(url: url, title: title)) }
        Self.save(pins, "browser.pins")
    }

    func visit(_ url: String, title: String) {
        guard url.hasPrefix("http") else { return }
        history.removeAll { $0.url == url }
        history.insert(WebPage(url: url, title: title), at: 0)
        if history.count > Self.limit { history.removeLast(history.count - Self.limit) }
        Self.save(history, "browser.history")
    }

    func forget(_ url: String) {
        history.removeAll { $0.url == url }
        Self.save(history, "browser.history")
    }

    func clearHistory() {
        // Nhật ký mạng và danh sách trang phải đi vòng cũng ghi tên trang đã mở.
        NetLog.shared.clear()
        WebTunnel.shared.routes.clear()
        Task { @MainActor in WebTunnel.shared.refresh() }
        history = []
        Self.save(history, "browser.history")
    }

    private static func load(_ key: String) -> [WebPage] {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([WebPage].self, from: $0) } ?? []
    }

    private static func save(_ pages: [WebPage], _ key: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(pages), forKey: key)
    }
}

enum WebAddress {
    static func host(_ url: String) -> String {
        let h = URL(string: url)?.host ?? url
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }

    /// Tên miền gốc: "a.b.com" thành "b.com", "a.b.com.vn" thành "b.com.vn".
    static func site(_ url: String) -> String {
        let parts = (URL(string: url)?.host ?? "").lowercased().split(separator: ".").map(String.init)
        guard parts.count > 2 else { return parts.joined(separator: ".") }
        let second = ["co", "com", "net", "org", "gov", "edu", "ac", "or", "ne", "go"].contains(parts[parts.count - 2])
        return parts.suffix(second && parts[parts.count - 1].count == 2 ? 3 : 2).joined(separator: ".")
    }

    /// Trang đăng nhập của các dịch vụ lớn, hay được mở trong cửa sổ con.
    static func isLogin(_ url: String) -> Bool {
        guard let address = URL(string: url), address.scheme == "https", let host = address.host?.lowercased() else { return false }
        let homes = ["accounts.google.com", "appleid.apple.com", "login.microsoftonline.com", "login.live.com", "id.zalo.me", "oauth.zaloapp.com",
                     "oauth.telegram.org", "access.line.me", "kauth.kakao.com", "accounts.kakao.com", "nid.naver.com", "id.twitch.tv"]
        if homes.contains(host) { return true }
        let path = address.path.lowercased()
        let services = ["facebook.com", "github.com", "discord.com", "twitter.com", "x.com", "amazon.com", "yahoo.com", "vk.com", "vk.ru"]
        return services.contains { host == $0 || host.hasSuffix("." + $0) } && (path.contains("oauth") || path.contains("/dialog/") || path.contains("/login"))
    }

    /// Chữ gõ vào thanh địa chỉ: địa chỉ thì mở, còn lại thì tìm trên Google hoặc DuckDuckGo.
    static func url(from typed: String) -> URL? {
        let t = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return nil }
        if t.wholeMatch(of: #/[a-zA-Z][a-zA-Z0-9+.-]*:(?!\d).*/#) != nil { return URL(string: t) }
        if isHome(t) { return URL(string: "http://" + t) }
        if t.wholeMatch(of: #/[^\s/]+\.[a-zA-Z]{2,}(:\d+)?([/?#]\S*)?/#) != nil { return URL(string: "https://" + t) }
        return search(t)
    }

    /// Máy trong nhà: địa chỉ số, "localhost" hay tên ".local", có thể kèm cổng và đường dẫn. Các máy này thường không có https.
    private static func isHome(_ t: String) -> Bool {
        guard let m = t.wholeMatch(of: #/([A-Za-z0-9.-]+)(:\d{1,5})?([/?#]\S*)?/#) else { return false }
        let host = m.1.lowercased()
        if host == "localhost" || [".local", ".lan", ".home.arpa"].contains(where: { host.hasSuffix($0) && host.count > $0.count }) { return true }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy { $0.count <= 3 && UInt8($0) != nil }
    }

    static func search(_ text: String) -> URL? {
        URL(string: (Options.searchesDuck ? "https://duckduckgo.com/?q=" : "https://www.google.com/search?q=") + NasPath.escape(text))
    }

    /// Gợi ý của trang tìm kiếm khi đang gõ; hai nơi trả về cùng một kiểu danh sách.
    static func suggestions(_ text: String) async -> [String] {
        let place = Options.searchesDuck ? "https://duckduckgo.com/ac/?type=list&q="
            : "https://suggestqueries.google.com/complete/search?client=firefox&hl=vi&ie=utf8&oe=utf8&q="
        guard let url = URL(string: place + NasPath.escape(text)) else { return [] }
        guard let (data, _) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 5)),
              let json = try? JSONSerialization.jsonObject(with: data) as? [Any], json.count > 1 else { return [] }
        return Array((json[1] as? [String] ?? []).filter { $0.lowercased() != text.lowercased() }.prefix(5))
    }
}
