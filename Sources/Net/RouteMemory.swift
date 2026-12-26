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

    /// Tên gọi của "không tách" trong danh sách kiểu bị cắt.
    static let plain = "không"

    private static let key = "net.routes"
    /// Nhà mạng đổi cách chặn, nên lâu lâu phải thử lại đường thường.
    private static let life: TimeInterval = 14 * 86_400
    private static let limit = 400

    private let lock = NSLock()
    private var all: [String: Route]
    private var kind = "chưa rõ"
    /// Kiểu tách có được trả lời nhưng bị cắt trước khi bắt tay xong. Chỉ giữ tới khi tắt app.
    private var bad: [String: Set<String>] = [:]
    private var cutAt: [String: Date] = [:]

    init() {
        let saved = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([String: Route].self, from: $0) } ?? [:]
        all = saved.filter { $0.key.contains("|") }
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
    var count: Int { lock.withLock { Set(all.keys.map { $0.prefix { $0 != "|" } }).count } }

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
        }
    }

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
