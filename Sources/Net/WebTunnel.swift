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
    private var contexts: [String: NWParameters.PrivacyContext] = [:]
    private var webSession: (port: UInt16?, session: URLSession)?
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
        contexts = [:]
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
        proxy.allowFailover = true // proxy có trục trặc thì trang vẫn mở theo đường thường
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

    /// Các cách hỏi tên miền, thử lần lượt; `nil` là DNS của máy.
    func routes(for host: String) -> [NWParameters.PrivacyContext?] {
        if Self.isLocal(host) { return [nil] }
        let s = setting
        var out: [NWParameters.PrivacyContext?] = []
        if let chosen = context(s.dns, s.nextId) { out.append(chosen) } else { out.append(nil) }
        if s.rescues {
            if let spare = context(s.dns == "cloudflare" ? "google" : "cloudflare", "") { out.append(spare) }
        }
        return out
    }

    private func context(_ id: String, _ profile: String) -> NWParameters.PrivacyContext? {
        guard let dns = SecureDNS.named(id) else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if let known = contexts[id] { return known }
        let made = dns.context(profile: profile)
        contexts[id] = made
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
                self.connect(place.host, place.port, self.tunnel.routes(for: place.host), early: Array(all[end...]))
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

    private func connect(_ host: String, _ port: NWEndpoint.Port, _ routes: [NWParameters.PrivacyContext?], early: [UInt8]) {
        guard let route = routes.first else { return refuse("502 Bad Gateway") }
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true // mỗi mảnh đi thành một gói riêng
        tcp.connectionTimeout = 10
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 60
        let rules = NWParameters(tls: nil, tcp: tcp)
        rules.preferNoProxies = true
        if let route { rules.setPrivacyContext(route) }
        let made = NWConnection(host: .init(host), port: port, using: rules)
        far = made
        let once = Once()
        let giveUp: @Sendable () -> Void = {
            guard once.take() else { return }
            made.stateUpdateHandler = nil
            made.cancel()
            self.connect(host, port, Array(routes.dropFirst()), early: early)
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
        queue.asyncAfter(deadline: .now() + 11) { giveUp() }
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
