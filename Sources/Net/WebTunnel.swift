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
        /// Mọi trang hỏi DNS đã chọn; tắt thì chỉ trang nối không được bằng DNS của máy.
        var everywhere = true
        /// Nối không được thì hỏi lại ở DNS khác.
        var rescues = true

        var isOn: Bool { cuts || !dns.isEmpty || rescues }
        /// Lần đầu vào một trang thì hỏi DNS của máy trước.
        var startsAtMachine: Bool { dns.isEmpty || !everywhere }

        static func load() -> Setting {
            let d = UserDefaults.standard
            var s = Setting()
            s.cuts = d.object(forKey: "net.cuts") as? Bool ?? true
            s.cut = d.string(forKey: "net.cut").flatMap { ClientHello.Cut(rawValue: $0) } ?? .both
            s.dns = d.string(forKey: "net.dns") ?? ""
            s.nextId = d.string(forKey: "net.next") ?? ""
            s.everywhere = d.object(forKey: "net.everywhere") as? Bool ?? true
            s.rescues = d.object(forKey: "net.rescues") as? Bool ?? true
            return s
        }

        func save() {
            let d = UserDefaults.standard
            d.set(cuts, forKey: "net.cuts")
            d.set(cut.rawValue, forKey: "net.cut")
            d.set(dns, forKey: "net.dns")
            d.set(nextId, forKey: "net.next")
            d.set(everywhere, forKey: "net.everywhere")
            d.set(rescues, forKey: "net.rescues")
        }
    }

    private let lock = NSLock()
    private var current = Setting.load()
    private var openPort: UInt16?
    private var webSession: (guide: Guide?, session: URLSession)?
    /// Trình duyệt đang theo chỉ dẫn này; trống là mọi trang đi thẳng.
    private var guide: Guide?
    /// Trang đang mở chỉ vào được bằng HTTP/3: tạm gỡ cổng, vì còn khai một proxy nào, dù cho trang khác, là WebKit thôi
    /// dùng HTTP/3 ở mọi trang.
    private var isBare = false
    /// Máy chủ cổng không vào được vừa được đo thử, khỏi đo lại liên tục.
    private var measured: [String: Date] = [:]
    /// "máy chủ|loại mạng" → đường đã dò ra.
    private var scouted: [String: (road: Road, at: Date)] = [:]
    /// Hỏi DNS cũng đi qua proxy này, vì ở đây biết sẵn địa chỉ số của máy chủ DNS.
    private var dnsSession: (port: UInt16, session: URLSession)?
    private var known: [String: (addresses: [String], until: Date)] = [:]
    /// DNS vừa hỏi không được: cho đứng cuối hàng một phút, khỏi mỗi tên miền lại chờ một lần.
    private var resting: [String: Date] = [:]
    /// Tăng mỗi lần đổi cài đặt.
    private var era = 0
    private var entry: LocalPort!
    private var lines = 0
    let routes = RouteMemory()

    private let monitor = NWPathMonitor()
    private var network = "chưa rõ"
    private var offline = false
    private var leftAt: Date?
    // Chỉ đụng tới trên `entry.queue`.
    private var live: [ObjectIdentifier: TunnelLine] = [:]
    private var pathKey: String?
    private var isTicking = false

    private init() {
        entry = LocalPort("readerpm.tunnel", canMove: true, opened: { [weak self] port in
            guard let self else { return }
            Task { @MainActor in self.moved(to: port) }
        }, { [weak self] in
            guard let self else { return }
            TunnelLine(self, $0, self.entry.queue).begin()
        })
        monitor.pathUpdateHandler = { [weak self] in self?.pathChanged($0) }
        monitor.start(queue: entry.queue)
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
        resting = [:]
        era += 1
        // Kết nối cũ đi theo cài đặt cũ: việc mới thì mở phiên mới, việc đang tải vẫn chạy nốt.
        webSession = nil
        measured = [:]
        scouted = [:]
        isBare = false
        lock.unlock()
        routes.clear()
        NetLog.shared.add("đổi cài đặt mạng")
        entry.queue.async { self.sweep(1, "đổi cài đặt") }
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

    var networkName: String {
        lock.lock()
        defer { lock.unlock() }
        return network
    }

    var isOffline: Bool {
        lock.lock()
        defer { lock.unlock() }
        return offline
    }

    /// Mở proxy và trỏ trình duyệt vào. Gọi trước khi mở trang đầu tiên và mỗi lần quay lại app.
    /// `again`: trang vừa hỏng, đưa lại địa chỉ cổng cho trình duyệt dù số cổng không đổi.
    @MainActor
    func apply(again: Bool = false) async {
        lock.lock()
        let left = leftAt
        leftAt = nil
        lock.unlock()
        if let left {
            let away = Date().timeIntervalSince(left)
            NetLog.shared.add("quay lại app sau \(Int(away)) giây")
            // Kết nối nằm im lúc app ngủ có thể đã chết mà trình duyệt không biết.
            if away > 20 {
                dropDNSSession()
                entry.queue.async { self.sweep(20, "app vừa ngủ dậy") }
            }
        }
        point(to: setting.isOn ? await workingPort() : nil, again: again)
    }

    /// App ra nền.
    func left() {
        lock.lock()
        leftAt = Date()
        lock.unlock()
        NetLog.shared.add("rời app")
        NetLog.shared.flush()
    }

    /// iOS thu cổng lúc app ngủ mà có khi app vẫn tưởng còn mở, nên phải tự nối vào thử.
    private func workingPort() async -> UInt16? {
        if let port = try? await entry.start(), await Self.answers(port) { return port }
        NetLog.shared.add("cổng trong máy không trả lời, mở lại")
        for _ in 0..<3 {
            if let port = try? await entry.reopen(), await Self.answers(port) { return port }
            try? await Task.sleep(for: .milliseconds(300))
        }
        NetLog.shared.add("KHÔNG mở được cổng trong máy: trình duyệt tạm đi thẳng, không tách gói")
        return nil
    }

    /// Trình duyệt không nối được tới cổng dù app nối được: mở cổng mới, vẫn không được thì để trình duyệt đi thẳng.
    @MainActor
    func rescueBrowser(goesDirect: Bool) async {
        if goesDirect {
            NetLog.shared.add("trình duyệt không vào được cổng trong máy, tạm đi thẳng")
            return point(to: nil)
        }
        NetLog.shared.add("trình duyệt không vào được cổng trong máy, mở cổng mới")
        point(to: nil)
        guard let port = try? await entry.reopen(), await Self.answers(port) else { return }
        point(to: port)
    }

    private static func answers(_ port: UInt16) async -> Bool {
        guard let number = NWEndpoint.Port(rawValue: port) else { return false }
        let rules = NWParameters.tcp
        rules.preferNoProxies = true
        let link = NWConnection(host: "127.0.0.1", port: number, using: rules)
        let queue = DispatchQueue(label: "readerpm.tunnel.check")
        let once = Once()
        return await withCheckedContinuation { done in
            let tell: @Sendable (Bool) -> Void = { good in
                guard once.take() else { return }
                link.stateUpdateHandler = nil
                link.cancel()
                done.resume(returning: good)
            }
            link.stateUpdateHandler = { state in
                switch state {
                case .ready: tell(true)
                case .waiting, .failed: tell(false)
                default: break
                }
            }
            link.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 1.5) { tell(false) }
        }
    }

    /// Cổng vừa được mở lại ngoài lượt `apply`, có thể là số khác.
    @MainActor
    private func moved(to port: UInt16) {
        guard setting.isOn, lock.withLock({ openPort }) != port else { return }
        point(to: port)
    }

    @MainActor
    private func point(to found: UInt16?, again: Bool = false) {
        let new = lock.withLock({ isBare }) ? nil : found.flatMap { browserGuide($0) }
        lock.lock()
        let changed = guide != new
        openPort = found
        guide = new
        lock.unlock()
        for store in [WKWebsiteDataStore.default(), PrivateStore.current].compactMap({ $0 }) {
            if let new {
                if changed || again || store.proxyConfigurations.isEmpty { store.proxyConfigurations = new.proxies }
            } else if !store.proxyConfigurations.isEmpty {
                store.proxyConfigurations = []
            }
        }
        if changed { NetLog.shared.add(new?.text ?? "trình duyệt đi thẳng") }
    }

    // MARK: - Trang nào đi đường nào

    /// Trang nào qua cổng trong máy, trang nào đi thẳng. Qua cổng thì chỉ có TCP; đi thẳng thì WebKit dùng được HTTP/3,
    /// thứ mà bộ lọc của vài mạng không đọc được (HANDOFF 40).
    private struct Guide: Equatable {
        var port: UInt16
        /// Trống là mọi trang.
        var only: [String] = []
        var except: [String] = []

        func leads(_ host: String) -> Bool {
            func length(_ list: [String]) -> Int { list.filter { host == $0 || host.hasSuffix("." + $0) }.map(\.count).max() ?? -1 }
            let out = length(except)
            return only.isEmpty ? out < 0 : length(only) > out
        }

        var proxies: [ProxyConfiguration] {
            guard let number = NWEndpoint.Port(rawValue: port) else { return [] }
            var proxy = ProxyConfiguration(httpCONNECTProxy: .hostPort(host: "127.0.0.1", port: number))
            // Cho đi vòng thì trang DNS đã chặn vẫn mở theo đường thường, và lộ tên trang cho nhà mạng.
            proxy.allowFailover = false
            proxy.matchDomains = only
            proxy.excludedDomains = except
            return [proxy]
        }

        var text: String {
            only.isEmpty ? "trình duyệt đi qua cổng \(port)" + (except.isEmpty ? "" : ", trừ \(except.count) trang đi thẳng")
                : "trình duyệt đi thẳng, trừ \(only.count) trang qua cổng \(port)"
        }
    }

    /// Tự vượt chặn bật: trang nào cũng đi thẳng, chỉ trang đi thẳng không được mới qua cổng. Tắt mà có DNS riêng hay
    /// tách gói: trang nào cũng qua cổng, trừ trang cổng không vào được.
    private func browserGuide(_ port: UInt16) -> Guide? {
        let out = routes.domains(.direct)
        guard setting.rescues else { return Guide(port: port, except: out) }
        let only = routes.domains(.bypass)
        return only.isEmpty ? nil : Guide(port: port, only: only, except: out)
    }

    var wentBare: Bool { lock.withLock { isBare } }

    @MainActor
    func setBare(_ on: Bool) {
        guard lock.withLock({ isBare }) != on else { return }
        lock.withLock { isBare = on }
        refresh()
    }

    /// Đường đã dò ra trong nửa giờ qua.
    func road(_ host: String) -> Road? {
        let key = host.lowercased() + "|" + routes.network
        return lock.withLock { scouted[key].flatMap { Date().timeIntervalSince($0.at) < 1800 ? $0.road : nil } }
    }

    /// Trang này đi qua cổng theo danh sách đã nhớ, khỏi dò.
    func isSettled(_ host: String) -> Bool {
        let path = routes.path(host)
        return setting.rescues ? path == .bypass : path != .direct
    }

    /// Mạng vừa đổi hoặc trang hỏng: dò lại.
    func forgetRoad(_ host: String) { lock.withLock { scouted[host.lowercased() + "|" + routes.network] = nil } }

    /// Trình duyệt đang tới máy chủ này qua cổng trong máy.
    func leads(_ host: String) -> Bool {
        let guide = lock.withLock { self.guide }
        return guide?.leads(host.lowercased()) ?? false
    }

    /// Danh sách trang vừa đổi: báo cho trình duyệt.
    @MainActor
    func refresh() {
        guard setting.isOn, let port = lock.withLock({ openPort }) else { return }
        point(to: port)
    }

    /// Đường tới được một máy chủ.
    enum Road: Sendable {
        case direct
        /// Mạng cắt TCP, chỉ HTTP/3 qua được.
        case quic
        /// Qua cổng trong máy.
        case bypass
        case none
    }

    private enum Knock: Sendable {
        case open
        /// `isForged`: tên miền không có hoặc chứng chỉ của nơi khác, tức là DNS của máy không đáng tin.
        case shut(isForged: Bool)
    }

    /// Bắt tay với máy chủ rồi đóng, không hỏi gì.
    private static func knock(_ host: String, _ rules: NWParameters, within seconds: Double) async -> Knock {
        let link = NWConnection(host: NWEndpoint.Host(host), port: 443, using: rules)
        let queue = DispatchQueue(label: "readerpm.tunnel.knock")
        let once = Once()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { done in
                let tell: @Sendable (Knock) -> Void = { answer in
                    guard once.take() else { return }
                    link.stateUpdateHandler = nil
                    link.cancel()
                    done.resume(returning: answer)
                }
                link.stateUpdateHandler = { state in
                    switch state {
                    case .ready: tell(.open)
                    case let .waiting(error), let .failed(error):
                        switch error {
                        case .tls, .dns: tell(.shut(isForged: true))
                        default: tell(.shut(isForged: false))
                        }
                    case .cancelled: tell(.shut(isForged: false))
                    default: break
                    }
                }
                link.start(queue: queue)
                queue.asyncAfter(deadline: .now() + seconds) { tell(.shut(isForged: false)) }
            }
        } onCancel: {
            link.cancel()
        }
    }

    /// Những đường đã biết là hỏng, để đường sau khỏi chờ hết giờ.
    private final class Gone: @unchecked Sendable {
        private let lock = NSLock()
        private var roads = Set<Road>()

        func add(_ road: Road) { lock.withLock { _ = roads.insert(road) } }

        func wait(_ seconds: Double, or isEnough: (Set<Road>) -> Bool) async {
            let start = Date()
            while !Task.isCancelled && Date().timeIntervalSince(start) < seconds && !isEnough(lock.withLock { roads }) {
                try? await Task.sleep(for: .milliseconds(20))
            }
        }
    }

    /// Dò đường tới máy chủ trước khi để WebKit nối: WebKit mà đã nối vào chỗ im lặng thì kẹt cả phút, đổi đường giữa
    /// chừng cũng không thoát. Thử thẳng, rồi HTTP/3, rồi qua cổng; đường trước hỏng hoặc chậm thì gọi đường sau, đường
    /// nào thông trước thì lấy.
    func scout(_ host: String) async -> Road {
        let host = host.lowercased(), home = routes.network, key = host + "|" + home
        guard setting.isOn, !Self.isLocal(host), SecureDNS.fixed[host] == nil, !isOffline else { return .none }
        if let had = self.road(host) { return had }
        let start = Date()
        let gone = Gone()
        let road = await withTaskGroup(of: Road?.self) { group in
            group.addTask {
                switch await Self.knock(host, Self.straight(), within: 10) {
                case .open: return .direct
                case let .shut(isForged):
                    if isForged { _ = self.distrust(host) }
                    gone.add(.direct)
                    return nil
                }
            }
            group.addTask {
                await gone.wait(1.2) { $0.contains(.direct) }
                if !Task.isCancelled, case .open = await Self.knock(host, Self.quicRules(), within: 6) { return .quic }
                gone.add(.quic)
                return nil
            }
            group.addTask {
                await gone.wait(3) { $0.contains(.direct) && $0.contains(.quic) }
                if !Task.isCancelled, let rules = self.throughRules(), case .open = await Self.knock(host, rules, within: 20) { return .bypass }
                return nil
            }
            for await road in group {
                if let road {
                    group.cancelAll()
                    return road
                }
            }
            return Road.none
        }
        guard !isOffline, home == routes.network else { return .none }
        lock.withLock {
            if scouted.count > 500 { scouted = [:] }
            // Không đường nào thông: có thể chỉ chập chờn, lần sau dò lại.
            if road != .none { scouted[key] = (road, Date()) }
        }
        let name = [Road.quic: "chỉ HTTP/3 tới được", .bypass: "đi thẳng không được, cho qua cổng", .none: "không đường nào tới được"][road]
        if let name { NetLog.shared.add("dò \(host): \(name), \(Int(Date().timeIntervalSince(start) * 1000)) ms") }
        return road
    }

    private static func straight() -> NWParameters {
        let rules = NWParameters.tls
        rules.preferNoProxies = true
        return rules
    }

    private static func quicRules() -> NWParameters {
        let rules = NWParameters(quic: NWProtocolQUIC.Options(alpn: ["h3"]))
        rules.preferNoProxies = true
        return rules
    }

    private func throughRules() -> NWParameters? {
        guard let proxy = proxy(port) else { return nil }
        let rules = NWParameters.tls
        let context = NWParameters.PrivacyContext(description: "readerpm.scout")
        context.proxyConfigurations = [proxy]
        rules.setPrivacyContext(context)
        return rules
    }

    /// Cổng trong máy thử hết cách mà không vào được: đi thẳng được thì từ nay để máy chủ này đi thẳng.
    func lost(_ host: String, _ port: NWEndpoint.Port) {
        routes.markLost(host)
        guard port == .https, routes.path(host) != .direct, !Self.isLocal(host), SecureDNS.fixed[host] == nil, !isOffline else { return }
        let home = routes.network, key = host + "|" + home
        let isFresh = lock.withLock {
            if let last = measured[key], Date().timeIntervalSince(last) < 30 { return false }
            if measured.count > 500 { measured = [:] }
            measured[key] = Date()
            return true
        }
        guard isFresh else { return }
        Task {
            var isOpen = false
            if case .open = await Self.knock(host, Self.straight(), within: 6) { isOpen = true }
            if !isOpen, case .open = await Self.knock(host, Self.quicRules(), within: 6) { isOpen = true }
            guard isOpen, home == routes.network else { return }
            routes.mark(host, .direct)
            NetLog.shared.add("\(host): đi thẳng thì được, từ nay để đi thẳng trên \(home)")
            await refresh()
        }
    }

    // MARK: - Mạng đổi, kết nối cũ

    /// WebKit chỉ thấy kết nối tới 127.0.0.1, không biết Wi-Fi đã đổi sang 4G, nên việc dọn là của app.
    private func pathChanged(_ path: NWPath) {
        let first = path.availableInterfaces.first
        let kind: String
        switch first?.type {
        case .wifi: kind = "Wi-Fi"
        case .cellular: kind = "4G/5G"
        case .wiredEthernet: kind = "dây"
        case nil: kind = "không có"
        default: kind = "khác (VPN?)"
        }
        let isOut = path.status == .unsatisfied
        let name = isOut ? "mất mạng" : kind
        let key = "\(isOut)|\(first?.name ?? "")|" + path.gateways.map { "\($0)" }.sorted().joined(separator: ",")
        guard key != pathKey else { return }
        let isFirst = pathKey == nil
        pathKey = key
        lock.lock()
        network = name
        routes.network = kind
        offline = isOut
        resting = [:]
        lock.unlock()
        NetLog.shared.add((isFirst ? "mạng: " : "ĐỔI MẠNG: ") + name)
        // Mỗi loại mạng có danh sách trang riêng.
        Task { @MainActor in self.refresh() }
        guard !isFirst else { return }
        dropDNSSession()
        sweep(3, "đổi mạng")
    }

    private func dropDNSSession() {
        lock.lock()
        // Chỉ bỏ đi, không huỷ: nơi khác có thể đang cầm phiên này, mở việc mới trên phiên đã huỷ là app văng.
        dnsSession = nil
        lock.unlock()
    }

    // Bốn hàm dưới chạy trên `entry.queue`.

    func opened(_ line: TunnelLine) -> Int {
        live[ObjectIdentifier(line)] = line
        tick()
        lock.lock()
        defer { lock.unlock() }
        lines += 1
        return lines
    }

    func closed(_ line: TunnelLine) { live[ObjectIdentifier(line)] = nil }

    /// Đóng các kết nối đã im lặng `seconds` giây; trình duyệt sẽ tự nối mới khi cần.
    private func sweep(_ seconds: TimeInterval, _ why: String) {
        let old = live.values.filter { Date().timeIntervalSince($0.lastMove) >= seconds }
        guard !old.isEmpty else { return }
        NetLog.shared.add("\(why): đóng \(old.count)/\(live.count) kết nối cũ")
        old.forEach { $0.close() }
    }

    /// Như readerPM: im hai chiều quá 5 phút thì đóng.
    private func tick() {
        guard !isTicking else { return }
        isTicking = true
        entry.queue.asyncAfter(deadline: .now() + 60) {
            self.isTicking = false
            self.sweep(300, "im quá 5 phút")
            if !self.live.isEmpty { self.tick() }
        }
    }

    private func proxy(_ port: UInt16?) -> ProxyConfiguration? {
        guard let port, let number = NWEndpoint.Port(rawValue: port) else { return nil }
        var proxy = ProxyConfiguration(httpCONNECTProxy: .hostPort(host: "127.0.0.1", port: number))
        proxy.allowFailover = false
        return proxy
    }

    /// Phiên tải cho phim và danh sách phim trên web.
    func session() -> URLSession {
        // Phim thì qua cổng trước: ở đó thấy rõ từng máy chủ hỏng ra sao, và thử được nhiều cách.
        let guide = port.map { Guide(port: $0) }
        lock.lock()
        defer { lock.unlock() }
        if let webSession, webSession.guide == guide { return webSession.session }
        let config = DownloadNet.configuration()
        if let guide { config.proxyConfigurations = guide.proxies }
        let made = URLSession(configuration: config)
        webSession = (guide, made)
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

        var id: String {
            switch self {
            case .machine: return "machine"
            case let .dns(dns): return dns.id
            }
        }
        var name: String {
            switch self {
            case .machine: return "DNS của máy"
            case let .dns(dns): return dns.name
            }
        }
    }

    /// Một lần thử: hỏi tên miền ở đâu, tách gói đầu kiểu nào (`nil` là để nguyên).
    struct Attempt: Sendable {
        let way: Way
        let cut: ClientHello.Cut?
    }

    /// Các cách hỏi tên miền: DNS đã chọn trước, rồi hai DNS dự phòng (AdGuard trước, như readerPM).
    private func ways(_ s: Setting) -> [Way] {
        let chosen = SecureDNS.named(s.dns)
        var out: [Way] = s.startsAtMachine ? [.machine] : []
        if let chosen { out.append(.dns(chosen)) }
        guard s.rescues else { return out }
        let family = s.dns.split(separator: "-").first.map(String.init) ?? ""
        out += ["adguard", "cloudflare", "google"].filter { $0 != family }.prefix(2).compactMap { SecureDNS.named($0).map { .dns($0) } }
        lock.lock()
        defer { lock.unlock() }
        let now = Date()
        let isResting = { (way: Way) in self.resting[way.id].map { $0 > now } ?? false }
        return out.filter { !isResting($0) } + out.filter(isResting)
    }

    /// Các lần thử cho một máy chủ, dừng ở lần đầu tiên máy chủ trả lời.
    func attempts(for host: String) -> [Attempt] {
        if Self.isLocal(host) { return [Attempt(way: .machine, cut: nil)] }
        let s = setting
        let cut = s.cuts ? s.cut : nil
        // Bị cắt ngay sau gói đầu là nhà mạng vẫn đọc được tên trang: thử tách kiểu khác.
        let others: [ClientHello.Cut] = s.cuts && s.rescues ? [.both, .tcp, .many, .slow, .slow2, .tls].filter { $0 != s.cut } : []
        if SecureDNS.fixed[host] != nil {
            return [Attempt(way: .machine, cut: cut)] + others.prefix(2).map { Attempt(way: .machine, cut: $0) }
        }
        let ways = ways(s)
        var out = ways.map { Attempt(way: $0, cut: cut) }
        let sure = ways.first { $0.id != "machine" } ?? .machine
        out += others.map { Attempt(way: sure, cut: $0) }
        // Chính cách tách có khi làm máy chủ hoặc bộ lọc cắt: lần cuối gửi nguyên gói.
        if cut != nil && s.rescues { out.append(Attempt(way: sure, cut: nil)) }
        // Lần trước vào được bằng cách nào thì thử cách đó trước.
        if s.rescues, let had = routes.route(host),
           let i = out.firstIndex(where: { $0.way.id == had.way && $0.cut?.rawValue == had.cut }) {
            out.insert(out.remove(at: i), at: 0)
        }
        guard s.rescues else { return out }
        // Kiểu tách từng bị cắt giữa lúc bắt tay trên mạng này thì bỏ qua; kiểu nào cũng bị thì thử lại từ đầu.
        let bad = routes.badCuts(host), good = out.filter { !bad.contains($0.cut?.rawValue ?? RouteMemory.plain) }
        if good.isEmpty { routes.forgiveCuts(host) }
        return good.isEmpty ? out : good
    }

    /// Mọi đường vòng đều hỏng: thử đúng như Safari, hỏi DNS của máy và gửi nguyên gói. Trang nào Safari vào được thì app cũng phải vào được.
    func lastResort(for host: String) -> [Attempt] {
        let s = setting
        guard s.rescues, !Self.isLocal(host), SecureDNS.fixed[host] == nil else { return [] }
        let bad = routes.badCuts(host)
        return ((s.cuts && !s.startsAtMachine ? [Attempt(way: .machine, cut: s.cut)] : []) + [Attempt(way: .machine, cut: nil)])
            .filter { !bad.contains($0.cut?.rawValue ?? RouteMemory.plain) }
    }

    /// Trang trả chứng chỉ của nơi khác: DNS của máy có thể đã đưa địa chỉ giả. `true` là lần sau sẽ hỏi DNS khác.
    func distrust(_ host: String) -> Bool {
        let s = setting
        guard s.isOn, s.rescues, s.startsAtMachine, !Self.isLocal(host), routes.route(host) == nil,
              let way = ways(s).first(where: { $0.id != "machine" }) else { return false }
        routes.remember(host, way: way.id, cut: s.cuts ? s.cut.rawValue : nil)
        NetLog.shared.add("\(host): chứng chỉ sai, lần sau hỏi \(way.name)")
        let site = RouteMemory.site(host)
        entry.queue.async { self.live.values.filter { RouteMemory.site($0.host) == site }.forEach { $0.close() } }
        return true
    }

    enum Found: Sendable {
        case places([String])
        /// DNS cố ý chặn, hoặc không có trang này: đừng hỏi chỗ khác.
        case nothing
        case unreachable
    }

    func find(_ host: String, _ way: Way) async -> Found {
        if let fixed = SecureDNS.fixed[host] { return .places(fixed + [host]) }
        guard case let .dns(dns) = way else { return .places([host]) }
        #if DEBUG
        if silencesDNS { return .unreachable }
        #endif
        let key = dns.id + "|" + host
        if let had = remembered(key) { return had.isEmpty ? .nothing : .places(had) }
        let start = Date(), era = lock.withLock { self.era }
        var answer = await ask(dns, host)
        if answer == nil && Date().timeIntervalSince(start) < 3 && !isOffline {
            // Hỏng ngay thường là kết nối giữ từ trước đã chết; câu hỏi gửi bằng POST nên iOS không tự gửi lại.
            dropDNSSession()
            answer = await ask(dns, host)
        }
        guard let answer else {
            rest(dns.id, era)
            return .unreachable
        }
        remember(key, answer)
        return answer.addresses.isEmpty ? .nothing : .places(answer.addresses)
    }

    private func ask(_ dns: SecureDNS, _ host: String) async -> SecureDNS.Answer? {
        guard let session = askingSession() else { return nil }
        return try? await dns.lookup(host, profile: setting.nextId, session: session)
    }

    /// Mất mạng thì mọi DNS đều im, không phải lỗi của DNS nào.
    private func rest(_ id: String, _ asked: Int) {
        lock.lock()
        // Câu hỏi gửi từ trước lúc đổi cài đặt thì bị chính app cắt, không phải DNS hỏng.
        if !offline && asked == era { resting[id] = Date().addingTimeInterval(60) }
        lock.unlock()
        // Kết nối tới DNS có thể đã chết: lần sau mở cái mới.
        dropDNSSession()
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

    #if DEBUG
    /// Bài thử dẫn một cách hỏi tới máy giả: "machine|example.com" → địa chỉ, cổng.
    var detours: [String: (String, UInt16)] = [:]
    /// Bài thử giả như nhà mạng chặn mọi DNS ngoài.
    var silencesDNS = false
    /// Bài thử trỏ trình duyệt vào chỗ không ai nghe.
    @MainActor func mislead(to port: UInt16) {
        let wrong = Guide(port: port)
        lock.withLock { guide = wrong }
        WKWebsiteDataStore.default().proxyConfigurations = wrong.proxies
    }
    func loseForTest() async { await entry.loseForTest() }
    var liveForTest: Int { entry.queue.sync { live.count } }
    func sweepForTest() { entry.queue.sync { sweep(0, "bài thử") } }
    #endif
}

/// Việc chỉ được làm một lần; mỗi cái chỉ đụng tới trên một hàng đợi.
final class Once: @unchecked Sendable {
    private var used = false
    func take() -> Bool {
        defer { used = true }
        return !used
    }
}
