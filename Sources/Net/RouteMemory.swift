import Foundation

/// Trang nào phải đi vòng mới vào được thì nhớ cách đã vào được, lần sau dùng ngay, khỏi thử lại đường bị chặn.
/// readerPM nhớ như vậy trong `WebDoh.setSite`. Tính theo tên miền gốc.
final class RouteMemory: @unchecked Sendable {
    struct Route: Codable, Equatable {
        /// `machine` hoặc tên một `SecureDNS`.
        var way: String
        var cut: String?
        var at: Date
    }

    private static let key = "net.routes"
    /// Nhà mạng đổi cách chặn, nên lâu lâu phải thử lại đường thường.
    private static let life: TimeInterval = 14 * 86_400
    private static let limit = 400

    private let lock = NSLock()
    private var all: [String: Route]

    init() {
        all = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([String: Route].self, from: $0) } ?? [:]
    }

    static func site(_ host: String) -> String { WebAddress.site("https://" + host) }

    func route(_ host: String) -> Route? {
        lock.lock()
        defer { lock.unlock() }
        guard let had = all[Self.site(host)], Date().timeIntervalSince(had.at) < Self.life else { return nil }
        return had
    }

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return all.count
    }

    func remember(_ host: String, way: String, cut: String?) {
        edit { all in
            all[Self.site(host)] = Route(way: way, cut: cut, at: Date())
            if all.count > Self.limit, let oldest = all.min(by: { $0.value.at < $1.value.at })?.key { all[oldest] = nil }
        }
    }

    func forget(_ host: String) { edit { $0[Self.site(host)] = nil } }

    func clear() { edit { $0 = [:] } }

    private func edit(_ change: (inout [String: Route]) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        let old = all
        change(&all)
        if all != old { UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: Self.key) }
    }
}
