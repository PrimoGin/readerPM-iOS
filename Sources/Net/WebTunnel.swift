import Foundation
import Network
import WebKit

/// Đường đi riêng của trình duyệt và phần tải phim web: proxy nhỏ trong máy (127.0.0.1), hỏi tên miền ở DNS đã
/// chọn và tách gói đầu để qua chặn của nhà mạng. Trang vẫn thấy một kết nối HTTPS bình thường; app không đọc được
/// nội dung. Chuyển từ `WebFrag` và `WebDoh` của readerPM. PikPak, NAS, dịch phụ đề không đi qua đây.
final class WebTunnel: @unchecked Sendable {
    static let shared = WebTunnel()

    struct Setting: Equatable, Sendable {
        var cuts = true
        var cut = ClientHello.Cut.both
        /// Trống là DNS của máy.
        var dns = ""
        var nextId = ""
        /// Nối không được thì hỏi lại ở DNS khác.
        var rescues = true

        var isOn: Bool { cuts || !dns.isEmpty || rescues }

        static func load() -> Setting {
            let d = UserDefaults.standard
            var s = Setting()
            s.cuts = d.object(forKey: "net.cuts") as? Bool ?? true
            s.cut = d.string(forKey: "net.cut").flatMap { ClientHello.Cut(rawValue: $0) } ?? .both
            s.dns = d.string(forKey: "net.dns") ?? ""
            s.nextId = d.string(forKey: "net.next") ?? ""
            s.rescues = d.object(forKey: "net.rescues") as? Bool ?? true
            return s
        }

        func save() {
            let d = UserDefaults.standard
            d.set(cuts, forKey: "net.cuts")
            d.set(cut.rawValue, forKey: "net.cut")
            d.set(dns, forKey: "net.dns")
            d.set(nextId, forKey: "net.next")
            d.set(rescues, forKey: "net.rescues")
        }
    }

    private let lock = NSLock()
    private var current = Setting.load()
    private var openPort: UInt16?
    private var webSession: (port: UInt16?, session: URLSession)?
    /// Hỏi DNS cũng đi qua proxy này, vì ở đây biết sẵn địa chỉ số của máy chủ DNS.
    private var dnsSession: (port: UInt16, session: URLSession)?
    private var known: [String: (addresses: [String], until: Date)] = [:]
    private var entry: LocalPort!
    private var lines = 0

    private init() {
        entry = LocalPort("readerpm.tunnel") { [weak self] in
            guard let self else { return }
            self.lock.lock()
            self.lines += 1
            self.lock.unlock()
            TunnelLine(self, $0, self.entry.queue).begin()
        }
    }

    var setting: Setting {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    func change(_ new: Setting) {
        new.save()
        lock.lock()
        current = new
        known = [:]
        // Kết nối cũ đi theo cài đặt cũ: việc mới thì mở phiên mới, việc đang tải vẫn chạy nốt.
        webSession?.session.finishTasksAndInvalidate()
        webSession = nil
        lock.unlock()
    }

    /// Cổng đang mở, để đưa cho phần khác trong app (yt-dlp). `nil` là đang tắt.
    var port: UInt16? {
        lock.lock()
        defer { lock.unlock() }
        return current.isOn ? openPort : nil
    }

    /// Số kết nối đã đi qua từ lúc mở app.
    var served: Int {
        lock.lock()
        defer { lock.unlock() }
        return lines
    }

    /// Mở proxy và trỏ trình duyệt vào. Gọi trước khi mở trang đầu tiên và mỗi lần quay lại app.
    @MainActor
    func apply() async {
        let on = setting.isOn
        let found: UInt16? = on ? try? await entry.start() : nil
        lock.lock()
        let changed = openPort != found
        openPort = found
        lock.unlock()
        let store = WKWebsiteDataStore.default()
        if let proxy = proxy(found) {
            if changed || store.proxyConfigurations.isEmpty { store.proxyConfigurations = [proxy] }
        } else if !store.proxyConfigurations.isEmpty {
            store.proxyConfigurations = []
        }
    }

    private func proxy(_ port: UInt16?) -> ProxyConfiguration? {
        guard let port, let number = NWEndpoint.Port(rawValue: port) else { return nil }
        var proxy = ProxyConfiguration(httpCONNECTProxy: .hostPort(host: "127.0.0.1", port: number))
        // Cho đi vòng thì trang DNS đã chặn vẫn mở theo đường thường, và lộ tên trang cho nhà mạng.
        proxy.allowFailover = false
        return proxy
    }

    /// Phiên tải cho phim và danh sách phim trên web.
    func session() -> URLSession {
        let port = port
        lock.lock()
        defer { lock.unlock() }
        if let webSession, webSession.port == port { return webSession.session }
        webSession?.session.finishTasksAndInvalidate()
        let config = DownloadNet.configuration()
        if let proxy = proxy(port) { config.proxyConfigurations = [proxy] }
        let made = URLSession(configuration: config)
        webSession = (port, made)
        return made
    }

    // MARK: - Hỏi tên miền ở đâu

    /// Địa chỉ số và máy trong nhà: DNS ngoài không biết, cũng không cần đi vòng.
    static func isLocal(_ host: String) -> Bool {
        !host.contains(".") || IPv4Address(host) != nil || host.contains(":")
            || [".local", ".lan", ".home", ".internal", ".ts.net", ".arpa"].contains { host.lowercased().hasSuffix($0) }
    }

    enum Way: Sendable {
        /// Để iPhone tự hỏi DNS của mạng đang dùng.
        case machine
        case dns(SecureDNS)
    }

    /// Các cách hỏi tên miền, thử lần lượt tới khi nối được.
    func ways(for host: String) -> [Way] {
        if Self.isLocal(host) || SecureDNS.fixed[host] != nil { return [.machine] }
        let s = setting
        let chosen = SecureDNS.named(s.dns)
        var out: [Way] = [chosen.map { .dns($0) } ?? .machine]
        if s.rescues, let spare = SecureDNS.named(s.dns.hasPrefix("cloudflare") ? "google" : "cloudflare") { out.append(.dns(spare)) }
        return out
    }

    enum Found: Sendable {
        case places([String])
        /// DNS anh chọn cố ý chặn, hoặc không có trang này: đừng hỏi chỗ khác.
        case nothing
        case unreachable
    }

    func find(_ host: String, _ way: Way) async -> Found {
        if let fixed = SecureDNS.fixed[host] { return .places(fixed + [host]) }
        guard case let .dns(dns) = way else { return .places([host]) }
        let key = dns.id + "|" + host
        if let had = remembered(key) { return had.isEmpty ? .nothing : .places(had) }
        guard let session = askingSession() else { return .unreachable }
        guard let answer = try? await dns.lookup(host, profile: setting.nextId, session: session) else { return .unreachable }
        remember(key, answer)
        return answer.addresses.isEmpty ? .nothing : .places(answer.addresses)
    }

    private func remembered(_ key: String) -> [String]? {
        lock.lock()
        defer { lock.unlock() }
        guard let had = known[key], had.until > Date() else { return nil }
        return had.addresses
    }

    private func remember(_ key: String, _ answer: SecureDNS.Answer) {
        lock.lock()
        defer { lock.unlock() }
        if known.count > 2000 { known = [:] }
        known[key] = (answer.addresses, Date().addingTimeInterval(answer.seconds))
    }

    private func askingSession() -> URLSession? {
        lock.lock()
        defer { lock.unlock() }
        guard let openPort, let proxy = proxy(openPort) else { return nil }
        if let dnsSession, dnsSession.port == openPort { return dnsSession.session }
        let config = URLSessionConfiguration.ephemeral
        config.proxyConfigurations = [proxy]
        config.urlCache = nil
        let made = URLSession(configuration: config)
        dnsSession = (openPort, made)
        return made
    }
}

/// Một kết nối đi qua proxy: đọc lời xin CONNECT, nối tới trang, gửi gói đầu theo cách tách, rồi chuyển hai chiều.
private final class TunnelLine: @unchecked Sendable {
    /// Một lần nối chỉ có một kết quả; chỉ đụng tới trên `queue`.
    private final class Once: @unchecked Sendable {
        private var used = false
        func take() -> Bool {
            defer { used = true }
            return !used
        }
    }

    private let tunnel: WebTunnel
    private let near: NWConnection
    private let queue: DispatchQueue
    private var far: NWConnection?
    private var finished = 0

    init(_ tunnel: WebTunnel, _ near: NWConnection, _ queue: DispatchQueue) {
        self.tunnel = tunnel
        self.near = near
        self.queue = queue
    }

    // Mọi hàm chạy trên `queue`. Các closure giữ `self` tới khi hai đầu đóng.

    func begin() {
        near.stateUpdateHandler = { state in
            if case .failed = state { self.close() }
        }
        near.start(queue: queue)
        readRequest([])
    }

    private func close() {
        near.stateUpdateHandler = nil
        far?.stateUpdateHandler = nil
        near.cancel()
        far?.cancel()
    }

    private func readRequest(_ have: [UInt8]) {
        near.receive(minimumIncompleteLength: 1, maximumLength: 8192) { data, _, complete, error in
            let all = have + (data ?? Data())
            if let end = Self.headerEnd(all) {
                let words = String(decoding: all[..<end], as: UTF8.self).prefix { $0 != "\r\n" && $0 != "\n" }.split(separator: " ")
                guard words.count >= 2, words[0].uppercased() == "CONNECT", let place = Self.place(String(words[1])) else {
                    return self.refuse("405 Method Not Allowed")
                }
                self.look(place.host, place.port, self.tunnel.ways(for: place.host), early: Array(all[end...]))
            } else if complete || error != nil || all.count > 16_384 {
                self.close()
            } else {
                self.readRequest(all)
            }
        }
    }

    private static func headerEnd(_ d: [UInt8]) -> Int? {
        guard d.count >= 4 else { return nil }
        for i in 3..<d.count where d[i] == 10 && d[i - 1] == 13 && d[i - 2] == 10 && d[i - 3] == 13 { return i + 1 }
        return nil
    }

    static func place(_ text: String) -> (host: String, port: NWEndpoint.Port)? {
        guard let colon = text.lastIndex(of: ":"), let number = UInt16(text[text.index(after: colon)...]),
              let port = NWEndpoint.Port(rawValue: number) else { return nil }
        let host = text[..<colon].trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        return host.isEmpty ? nil : (host, port)
    }

    private func refuse(_ text: String) {
        near.send(content: Data("HTTP/1.1 \(text)\r\nConnection: close\r\n\r\n".utf8), completion: .contentProcessed { _ in self.close() })
    }

    /// Hỏi địa chỉ theo cách đầu danh sách rồi nối; không được thì sang cách sau.
    private func look(_ host: String, _ port: NWEndpoint.Port, _ ways: [WebTunnel.Way], early: [UInt8]) {
        guard let way = ways.first else { return refuse("502 Bad Gateway") }
        let rest = Array(ways.dropFirst())
        Task {
            let found = await self.tunnel.find(host, way)
            self.queue.async {
                switch found {
                case let .places(places): self.connect(Array(places.prefix(3)), port, early: early) { self.look(host, port, rest, early: early) }
                case .nothing: self.refuse("502 Bad Gateway")
                case .unreachable: self.look(host, port, rest, early: early)
                }
            }
        }
    }

    private func connect(_ places: [String], _ port: NWEndpoint.Port, early: [UInt8], otherwise: @escaping @Sendable () -> Void) {
        guard let place = places.first else { return otherwise() }
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true // mỗi mảnh đi thành một gói riêng
        tcp.connectionTimeout = 8
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 60
        let rules = NWParameters(tls: nil, tcp: tcp)
        rules.preferNoProxies = true
        let made = NWConnection(host: .init(place), port: port, using: rules)
        far = made
        let once = Once()
        let giveUp: @Sendable () -> Void = {
            guard once.take() else { return }
            made.stateUpdateHandler = nil
            made.cancel()
            self.connect(Array(places.dropFirst()), port, early: early, otherwise: otherwise)
        }
        made.stateUpdateHandler = { state in
            switch state {
            case .ready:
                guard once.take() else { return }
                made.stateUpdateHandler = { if case .failed = $0 { self.close() } }
                self.near.send(content: Data("HTTP/1.1 200 Connection Established\r\n\r\n".utf8), completion: .contentProcessed { _ in })
                self.readFirst(early)
            case .waiting, .failed:
                giveUp()
            default:
                break
            }
        }
        made.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 9) { giveUp() }
    }

    // MARK: - Gói đầu

    private func readFirst(_ have: [UInt8]) {
        let setting = tunnel.setting
        if let length = ClientHello.length(have) {
            if length == 0 || !setting.cuts { return sendAll([have]) }
            if have.count >= length {
                let rest = Array(have[length...])
                return sendAll(ClientHello.pieces(Array(have[..<length]), setting.cut) + (rest.isEmpty ? [] : [rest]))
            }
        }
        near.receive(minimumIncompleteLength: 1, maximumLength: 32_768) { data, _, complete, error in
            guard let data, !data.isEmpty else {
                if complete || error != nil { self.close() } else { self.readFirst(have) }
                return
            }
            self.readFirst(have + data)
        }
    }

    private func sendAll(_ pieces: [[UInt8]]) {
        guard let far else { return }
        guard let first = pieces.first else {
            pump(from: near, to: far)
            pump(from: far, to: near)
            return
        }
        far.send(content: Data(first), completion: .contentProcessed { error in
            if error != nil { return self.close() }
            // Nghỉ một chút để hệ thống không gộp hai mảnh làm một gói.
            self.queue.asyncAfter(deadline: .now() + .milliseconds(2)) { self.sendAll(Array(pieces.dropFirst())) }
        })
    }

    // MARK: - Chuyển hai chiều

    private func pump(from: NWConnection, to: NWConnection) {
        from.receive(minimumIncompleteLength: 1, maximumLength: 262_144) { data, _, complete, error in
            if error != nil { return self.close() }
            let sent: @Sendable (NWError?) -> Void = { failure in
                if failure != nil { return self.close() }
                if !complete { return self.pump(from: from, to: to) }
                self.finished += 1
                if self.finished == 2 { self.close() }
            }
            if complete {
                to.send(content: data, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed(sent))
            } else {
                to.send(content: data ?? Data(), completion: .contentProcessed(sent))
            }
        }
    }
}
