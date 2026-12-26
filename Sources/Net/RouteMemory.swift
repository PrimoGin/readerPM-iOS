import Foundation

/// Trang nào phải đi vòng mới vào được thì nhớ cách đã vào được, lần sau dùng ngay, khỏi thử lại đường bị chặn.
/// Nhớ riêng cho từng loại mạng: cách qua được trên 4G có khi không qua được trên Wi-Fi. Cách nhớ theo tên miền gốc;
/// kiểu tách bị cắt thì nhớ theo đúng tên máy chủ, vì bộ lọc đọc tên đó.
final class RouteMemory: @unchecked Sendable {
    struct Route: Codable, Equatable {
        /// `machine` hoặc tên một `SecureDNS`.
        var way: String
        var cut: String?
        var at: Date
    }

    /// Trình duyệt tới trang này bằng đường nào.
    enum Path: String, Codable {
        /// Qua cổng trong máy: DNS riêng, tách gói.
        case bypass
        /// Đi thẳng như Safari, dùng được cả HTTP/3.
        case direct
    }

    private struct Mark: Codable, Equatable {
        var path: Path
        var at: Date
    }

    /// Tên gọi của "không tách" trong danh sách kiểu bị cắt.
    static let plain = "không"

    private static let key = "net.routes"
    private static let markKey = "net.paths"
    /// Nhà mạng đổi cách chặn, nên lâu lâu phải thử lại đường thường.
    private static let life: TimeInterval = 14 * 86_400
    private static let limit = 400

    private let lock = NSLock()
    private var all: [String: Route]
    private var kind = "chưa rõ"
    /// Kiểu tách có được trả lời nhưng bị cắt trước khi bắt tay xong. Chỉ giữ tới khi tắt app.
    private var bad: [String: Set<String>] = [:]
    private var cutAt: [String: Date] = [:]
    /// Tên miền → đường đã chọn cho nó, tính cả tên miền con.
    private var marks: [String: Mark]
    /// Lúc cổng trong máy thử hết cách mà không vào được máy chủ này.
    private var lostAt: [String: Date] = [:]
    private var refusedAt: [String: Date] = [:]

    init() {
        let saved = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([String: Route].self, from: $0) } ?? [:]
        all = saved.filter { $0.key.contains("|") }
        marks = UserDefaults.standard.data(forKey: Self.markKey).flatMap { try? JSONDecoder().decode([String: Mark].self, from: $0) } ?? [:]
    }

    /// Loại mạng đang dùng: Wi-Fi, 4G/5G…
    var network: String {
        get { lock.withLock { kind } }
        set { lock.withLock { kind = newValue } }
    }

    static func site(_ host: String) -> String { WebAddress.site("https://" + host) }

    func route(_ host: String) -> Route? {
        lock.withLock {
            guard let had = all[Self.site(host) + "|" + kind], Date().timeIntervalSince(had.at) < Self.life else { return nil }
            return had
        }
    }

    /// Số trang đang đi vòng, mỗi trang tính một lần dù có ở mấy mạng.
    var count: Int {
        lock.withLock {
            let keys = Array(all.keys) + marks.filter { $0.value.path == .bypass }.map(\.key)
            return Set(keys.map { key in Self.site(String(key.prefix { $0 != "|" })) }).count
        }
    }

    func remember(_ host: String, way: String, cut: String?) {
        edit { all in
            all[Self.site(host) + "|" + kind] = Route(way: way, cut: cut, at: Date())
            if all.count > Self.limit, let oldest = all.min(by: { $0.value.at < $1.value.at })?.key { all[oldest] = nil }
        }
    }

    func forget(_ host: String) { edit { $0[Self.site(host) + "|" + kind] = nil } }

    func clear() {
        edit { $0 = [:] }
        lock.withLock {
            bad = [:]
            cutAt = [:]
            lostAt = [:]
            marks = [:]
            UserDefaults.standard.removeObject(forKey: Self.markKey)
        }
    }

    // MARK: - Đi thẳng hay qua cổng

    /// Tên miền gần nhất với `host` quyết định.
    func path(_ host: String) -> Path? {
        lock.withLock {
            var name = Substring(host.lowercased())
            while true {
                if let mark = marks[String(name) + "|" + kind], Date().timeIntervalSince(mark.at) < Self.life { return mark.path }
                guard let dot = name.firstIndex(of: ".") else { return nil }
                name = name[name.index(after: dot)...]
            }
        }
    }

    /// Các tên miền đang đi đường `path` trên mạng này.
    func domains(_ path: Path) -> [String] {
        lock.withLock {
            marks.filter { $0.key.hasSuffix("|" + kind) && $0.value.path == path && Date().timeIntervalSince($0.value.at) < Self.life }
                .map { String($0.key.dropLast(kind.count + 1)) }.sorted()
        }
    }

    /// `path` trống là quên. Trang chính thì tính cả tên miền gốc, máy chủ phụ thì chỉ đúng nó.
    func mark(_ domain: String, _ path: Path?) {
        lock.withLock {
            let domain = domain.lowercased()
            marks = marks.filter { !($0.key.hasSuffix("|" + kind) && ($0.key == domain + "|" + kind || $0.key.hasSuffix("." + domain + "|" + kind))) }
            if let path { marks[domain + "|" + kind] = Mark(path: path, at: Date()) }
            if marks.count > Self.limit, let oldest = marks.min(by: { $0.value.at < $1.value.at })?.key { marks[oldest] = nil }
            UserDefaults.standard.set(try? JSONEncoder().encode(marks), forKey: Self.markKey)
        }
    }

    func markLost(_ host: String) {
        lock.withLock {
            if lostAt.count > 1000 { lostAt = [:] }
            lostAt[host] = Date()
        }
    }

    func markRefused(_ host: String) {
        lock.withLock {
            if refusedAt.count > 1000 { refusedAt = [:] }
            refusedAt[host] = Date()
        }
    }

    /// DNS vừa trả lời là không có trang này, hoặc cố ý chặn.
    func wasRefused(_ host: String, since date: Date) -> Bool { lock.withLock { refusedAt[host].map { $0 >= date } ?? false } }

    /// Cổng trong máy vừa thử hết cách với máy chủ này.
    func wasLost(_ host: String, since date: Date) -> Bool { lock.withLock { lostAt[host].map { $0 >= date } ?? false } }

    // MARK: - Kiểu tách bị cắt giữa lúc bắt tay

    func badCuts(_ host: String) -> Set<String> { lock.withLock { bad[host + "|" + kind] ?? [] } }

    func forgiveCuts(_ host: String) { lock.withLock { bad[host + "|" + kind] = nil } }

    func markBad(_ host: String, _ cut: String) {
        lock.withLock {
            if bad.count > 1000 { bad = [:] }
            bad[host + "|" + kind, default: []].insert(cut)
            if cutAt.count > 1000 { cutAt = [:] }
            cutAt[host] = Date()
        }
        edit { all in
            let key = Self.site(host) + "|" + kind
            if all[key]?.cut ?? Self.plain == cut { all[key] = nil }
        }
    }

    /// Vừa có kiểu tách của máy chủ này bị cắt: tải lại trang sẽ đi kiểu khác.
    func wasCut(_ host: String, since date: Date) -> Bool { lock.withLock { cutAt[host].map { $0 >= date } ?? false } }

    private func edit(_ change: (inout [String: Route]) -> Void) {
        lock.withLock {
            let old = all
            change(&all)
            if all != old { UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: Self.key) }
        }
    }
}
