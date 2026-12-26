import Foundation
import Network

/// Một kết nối đi qua proxy: đọc lời xin CONNECT, nối tới trang, gửi gói đầu theo cách tách, rồi chuyển hai chiều.
/// Máy chủ chưa trả lời byte nào mà bị cắt hoặc im lặng thì tự thử cách khác, trình duyệt không hay biết.
final class TunnelLine: @unchecked Sendable {
    private let tunnel: WebTunnel
    private let near: NWConnection
    private let queue: DispatchQueue
    private var far: NWConnection?
    private(set) var lastMove = Date()

    private(set) var host = ""
    private var port = NWEndpoint.Port.https
    private var number = 0
    private let began = Date()
    /// Thử tới đây thôi: WebKit bỏ cuộc sau 60 giây.
    private static let patience: TimeInterval = 52
    /// Máy chủ im sau lời chào chừng này thì thử kiểu khác (như readerPM), để đủ giờ cho mọi kiểu.
    private static let quiet: TimeInterval = 6

    private var plan: [WebTunnel.Attempt] = []
    private var step: WebTunnel.Attempt?
    /// Cách hỏi tên miền không nối được tới đâu cả: tách kiểu khác cũng vô ích.
    private var dead = Set<String>()
    private var tried = Set<String>()
    private var usedLast = false
    private var hasMore: Bool { !plan.isEmpty || !usedLast }
    /// Quá chừng này mà chưa vào được thì bỏ các cách còn lại, thử thẳng như Safari.
    private static let detourTime: TimeInterval = 38
    private var place = ""
    private var connectedIn = 0
    /// Đã có lần nào hỏng khi mạng vẫn còn.
    private var hasFailed = false
    private var notes: [String] = []

    /// Gói chào TLS, giữ lại để gửi được lần nữa.
    private var hello: [UInt8] = []
    /// Trình duyệt gửi thêm trong lúc chờ máy chủ trả lời.
    private var held = Data()
    private var isHolding = false
    private var isAccepted = false
    private var isAnswered = false
    /// Bắt tay xong: trình duyệt chỉ gửi tiếp khi đã nhận đủ phần trả lời của máy chủ.
    private var isProven = false
    private var isJudged = false
    private var isClosed = false
    /// Byte đã nhận từ máy chủ và đã gửi đi.
    private var got = 0, sent = 0
    /// Mạng lúc mở kết nối; đổi mạng giữa chừng thì không chấm kiểu tách.
    private var home = ""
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

    func close() {
        guard !isClosed else { return }
        isClosed = true
        if isAnswered { log("đóng sau \(Int(Date().timeIntervalSince(began))) giây, nhận \(Self.size(got)), gửi \(Self.size(sent))") }
        near.stateUpdateHandler = nil
        near.cancel()
        dropFar()
        tunnel.closed(self)
    }

    private func dropFar() {
        far?.stateUpdateHandler = nil
        far?.viabilityUpdateHandler = nil
        far?.cancel()
        far = nil
    }

    private func log(_ text: String) { NetLog.shared.add("#\(number) \(host) \(text)") }

    private static func size(_ n: Int) -> String { n < 10_240 ? "\(n) B" : "\(n / 1024) KB" }

    private static func ms(_ from: Date) -> Int { Int(Date().timeIntervalSince(from) * 1000) }

    private static func reason(_ error: NWError?) -> String {
        switch error {
        case let .posix(code)?:
            switch code {
            case .ECONNRESET: return "bị cắt (RESET)"
            case .ECONNREFUSED: return "bị từ chối (REFUSED)"
            case .ETIMEDOUT: return "quá giờ"
            case .ENETDOWN, .ENETUNREACH, .EHOSTUNREACH: return "không có đường tới (\(code.rawValue))"
            default: return "lỗi \(code.rawValue)"
            }
        case let .dns(code)?: return "DNS lỗi \(code)"
        case nil: return "bị đóng"
        default: return "lỗi khác"
        }
    }

    // MARK: - Lời xin của trình duyệt

    private func readRequest(_ have: [UInt8]) {
        near.receive(minimumIncompleteLength: 1, maximumLength: 8192) { data, _, complete, error in
            guard !self.isClosed else { return }
            let all = have + (data ?? Data())
            if let end = Self.headerEnd(all) {
                let words = String(decoding: all[..<end], as: UTF8.self).prefix { $0 != "\r\n" && $0 != "\n" }.split(separator: " ")
                guard words.count >= 2, words[0].uppercased() == "CONNECT", let place = Self.place(String(words[1])) else {
                    return self.refuse("405 Method Not Allowed")
                }
                self.host = place.host
                self.port = place.port
                self.number = self.tunnel.opened(self)
                self.home = self.tunnel.routes.network
                self.held = Data(all[end...])
                self.plan = self.tunnel.attempts(for: place.host)
                self.next()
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

    // MARK: - Thử lần lượt

    private func next() {
        guard !isClosed else { return }
        while let first = plan.first, dead.contains(first.way.id) { plan.removeFirst() }
        if (plan.isEmpty || Date().timeIntervalSince(began) > Self.detourTime) && !usedLast && !tunnel.isOffline {
            usedLast = true
            plan = tunnel.lastResort(for: host).filter { !dead.contains($0.way.id) }
        }
        guard !plan.isEmpty, Date().timeIntervalSince(began) < Self.patience else { return giveUp() }
        let step = plan.removeFirst()
        self.step = step
        Task {
            let found = await self.tunnel.find(self.host, step.way)
            self.queue.async {
                guard !self.isClosed else { return }
                switch found {
                case let .places(places):
                    self.connect(Array(places.prefix(3)), step)
                case .nothing:
                    self.notes.append("\(step.way.name): không có trang này hoặc DNS chặn")
                    self.giveUp(isRefused: true)
                case .unreachable:
                    self.failed(step, "hỏi không được")
                }
            }
        }
    }

    /// Không nối được theo cách hỏi tên miền này.
    private func failed(_ step: WebTunnel.Attempt, _ why: String) {
        notes.append("\(step.way.name): \(why)")
        dead.insert(step.way.id)
        if tunnel.isOffline {
            plan = []
        } else {
            hasFailed = true
        }
        next()
    }

    /// `isRefused`: DNS đã chọn cố ý chặn trang này, đừng cho đi thẳng.
    private func giveUp(isRefused: Bool = false) {
        log("HỎNG sau \(Self.ms(began)) ms · " + notes.joined(separator: " | "))
        if isRefused { tunnel.routes.markRefused(host) }
        if hasFailed {
            tunnel.routes.forget(host)
            if !isRefused { tunnel.lost(host, port) }
        }
        if isAccepted { close() } else { refuse("502 Bad Gateway") }
    }

    private func connect(_ places: [String], _ step: WebTunnel.Attempt, _ why: String = "không có địa chỉ") {
        guard let place = places.first else { return failed(step, why) }
        // Máy chủ DNS thì chờ ngắn, để địa chỉ thứ hai còn kịp trước khi lượt hỏi hết giờ.
        let wait: Double = SecureDNS.fixed[host] != nil ? 3 : plan.isEmpty && places.count == 1 ? 10 : 6
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true // mỗi mảnh đi thành một gói riêng
        tcp.connectionTimeout = Int(wait) + 1
        // Gửi đi 15 giây mà không ai nhận thì coi như đứt, đừng để trang quay mãi.
        tcp.connectionDropTime = 15
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 60
        tcp.keepaliveInterval = 10
        tcp.keepaliveCount = 3
        let rules = NWParameters(tls: nil, tcp: tcp)
        rules.preferNoProxies = true
        var target = (place, port)
        #if DEBUG
        if let detour = tunnel.detours["\(step.way.id)|\(host)"], let number = NWEndpoint.Port(rawValue: detour.1) { target = (detour.0, number) }
        #endif
        let made = NWConnection(host: .init(target.0), port: target.1, using: rules)
        far = made
        let start = Date()
        let once = Once()
        let giveUp: @Sendable (String) -> Void = { why in
            guard once.take() else { return }
            made.stateUpdateHandler = nil
            made.cancel()
            guard !self.isClosed else { return }
            self.connect(Array(places.dropFirst()), step, (place == self.host ? "" : place + " ") + why)
        }
        made.stateUpdateHandler = { state in
            switch state {
            case .ready:
                guard once.take() else { return }
                made.stateUpdateHandler = { if case let .failed(error) = $0 { self.broke(made, Self.reason(error)) } }
                made.viabilityUpdateHandler = { self.viable($0, made) }
                self.isViable = true
                self.connectedIn = Self.ms(start)
                self.connected(made, step)
            case let .waiting(error):
                // Mạng chưa kịp lên (vừa mở máy, vừa đổi Wi-Fi): chờ, có mạng là tự nối tiếp.
                if self.tunnel.isOffline { return }
                giveUp(Self.reason(error))
            case let .failed(error):
                giveUp(Self.reason(error))
            default:
                break
            }
        }
        made.start(queue: queue)
        queue.asyncAfter(deadline: .now() + wait) { giveUp("chờ \(Int(wait)) giây không nối được") }
    }

    private func connected(_ made: NWConnection, _ step: WebTunnel.Attempt) {
        guard !isClosed else { return made.cancel() }
        lastMove = Date()
        place = ""
        if case let .hostPort(host, _)? = made.currentPath?.remoteEndpoint { place = "\(host)" }
        // Cùng địa chỉ, cùng kiểu tách thì lần trước hỏng, lần này cũng vậy.
        let key = place + "|" + (step.cut?.rawValue ?? "")
        if !place.isEmpty, !tried.insert(key).inserted {
            dropFar()
            return next()
        }
        if !isAccepted {
            isAccepted = true
            near.send(content: Data("HTTP/1.1 200 Connection Established\r\n\r\n".utf8), completion: .contentProcessed { _ in })
        }
        if hello.isEmpty { readFirst() } else { greet() }
    }

    // MARK: - Gói đầu

    private func readFirst() {
        let have = [UInt8](held)
        if let length = ClientHello.length(have) {
            if length == 0 { return pass() }
            if have.count >= length {
                hello = Array(have[..<length])
                held = Data(have[length...])
                isHolding = !held.isEmpty
                greet()
                if !isHolding { readNear() }
                return
            }
        }
        near.receive(minimumIncompleteLength: 1, maximumLength: 32_768) { data, _, complete, error in
            guard !self.isClosed else { return }
            guard let data, !data.isEmpty else {
                if complete || error != nil { self.close() } else { self.readFirst() }
                return
            }
            self.held.append(data)
            self.readFirst()
        }
    }

    /// Không phải HTTPS: chuyển nguyên, không giữ gì để thử lại.
    private func pass() {
        guard let far else { return close() }
        isAnswered = true
        isProven = true
        sent += held.count
        report()
        remember()
        far.send(content: held, completion: .contentProcessed { _ in })
        held = Data()
        readNear()
        readFar(far)
    }

    private func greet() {
        guard let far, let step else { return close() }
        sent = hello.count
        got = 0
        send(step.cut.map { ClientHello.pieces(hello, $0) } ?? [hello], far, pause: step.cut?.pause ?? 0)
        waitAnswer(far)
    }

    private func send(_ pieces: [[UInt8]], _ to: NWConnection, pause: TimeInterval) {
        guard let first = pieces.first, to === far else { return }
        to.send(content: Data(first), completion: .contentProcessed { error in
            if let error { return self.broke(to, Self.reason(error)) }
            self.queue.asyncAfter(deadline: .now() + pause) { self.send(Array(pieces.dropFirst()), to, pause: pause) }
        })
    }

    private func waitAnswer(_ from: NWConnection) {
        let start = Date()
        from.receive(minimumIncompleteLength: 1, maximumLength: 262_144) { data, _, complete, error in
            guard from === self.far, !self.isClosed else { return }
            guard let data, let first = data.first else { return self.broke(from, Self.reason(error)) }
            // 0x15: máy chủ (hoặc bộ lọc) chê gói chào, có thể vì cách tách.
            if first == 0x15 && self.hasMore { return self.broke(from, "chê gói đầu") }
            self.isAnswered = true
            self.report(answer: Self.ms(start))
            self.watchHandshake()
            self.toNear(data, complete, from)
            if self.isHolding {
                self.isHolding = false
                let early = self.held
                self.held = Data()
                self.toFar(early, false)
            }
        }
        guard hasMore else { return }
        // Kiểu tách có nghỉ thì tính giờ từ lúc gửi xong.
        let wait = Self.quiet + (step?.cut?.pause ?? 0) * 2
        queue.asyncAfter(deadline: .now() + wait) {
            if from === self.far && !self.isAnswered { self.broke(from, "\(Int(wait)) giây không trả lời") }
        }
    }

    // MARK: - Chấm kiểu tách theo cả kết nối

    /// Có bộ lọc để vài KB đầu đi qua, đọc ra tên trang rồi mới cắt hoặc bỏ gói. Có trả lời đầu chưa phải là qua được:
    /// phải chờ trình duyệt gửi tiếp. Im 6 giây mà vẫn chưa bắt tay xong thì cắt luôn, khỏi để trang chờ hết giờ.
    private func watchHandshake() {
        guard !isProven && !hello.isEmpty else { return }
        let since = Date()
        queue.asyncAfter(deadline: .now() + Self.quiet) {
            guard !self.isProven, !self.isClosed else { return }
            let idle = Date().timeIntervalSince(self.lastMove)
            if idle < Self.quiet - 0.5 { return self.watchHandshake() }
            // App vừa bị iOS cho ngủ thì khoảng im này không nói lên điều gì.
            if Date().timeIntervalSince(since) < 15 { self.judge("im \(Int(Self.quiet)) giây") }
            self.close()
        }
    }

    /// Kết nối hỏng khi bắt tay chưa xong: kiểu tách này không qua được trên mạng này, lần sau thử kiểu khác.
    private func judge(_ why: String) {
        guard !isProven, !isJudged, !hello.isEmpty, got > 0, let step, !WebTunnel.isLocal(host), SecureDNS.fixed[host] == nil,
              !tunnel.isOffline, home == tunnel.routes.network else { return }
        isJudged = true
        guard tunnel.setting.rescues else {
            log("HỎNG giữa lúc bắt tay, nhận \(Self.size(got)) rồi \(why)")
            return tunnel.lost(host, port)
        }
        let cut = step.cut?.rawValue ?? RouteMemory.plain
        tunnel.routes.markBad(host, cut)
        log("HỎNG giữa lúc bắt tay, tách \(cut), nhận \(Self.size(got)) rồi \(why): lần sau trên \(home) thử kiểu khác")
    }

    /// Trình duyệt gửi tiếp sau trả lời của máy chủ: bắt tay xong, giờ mới nhớ cách này.
    private func prove() {
        guard !isProven else { return }
        isProven = true
        remember()
    }

    private func remember() {
        guard let step, hasFailed || !tunnel.routes.badCuts(host).isEmpty, !WebTunnel.isLocal(host), SecureDNS.fixed[host] == nil else { return }
        tunnel.routes.remember(host, way: step.way.id, cut: step.cut?.rawValue)
        log("bắt tay xong, đã nhớ cách này cho \(tunnel.routes.network): \(step.way.name), tách \(step.cut?.rawValue ?? RouteMemory.plain)")
    }

    /// Đầu bên kia hỏng. Chưa trả lời gì thì thử cách khác, đang chạy thì đóng để trình duyệt nối lại.
    private func broke(_ link: NWConnection, _ why: String) {
        guard !isClosed, link === far else { return }
        if isAnswered {
            judge(why)
            log("đứt: \(why)")
            return close()
        }
        dropFar()
        if let step {
            notes.append("\(step.way.name)\(place.isEmpty ? "" : " " + place), tách \(step.cut?.rawValue ?? "không"): \(why)")
        }
        if tunnel.isOffline { plan = [] } else { hasFailed = true }
        next()
    }

    /// Đường mạng dưới kết nối vừa mất: cho 4 giây để quay lại.
    private func viable(_ good: Bool, _ link: NWConnection) {
        isViable = good
        guard !good else { return }
        queue.asyncAfter(deadline: .now() + 4) { if !self.isViable { self.broke(link, "mất đường mạng") } }
    }
    private var isViable = true

    private func report(answer: Int? = nil) {
        guard let step else { return }
        var text = "\(step.way.name) \(place) · nối \(connectedIn) ms"
        if let answer { text += ", trả lời \(answer) ms" }
        if !notes.isEmpty { text += " · trước đó: " + notes.joined(separator: " | ") }
        log(text)
    }

    // MARK: - Chuyển hai chiều

    private func readNear() {
        near.receive(minimumIncompleteLength: 1, maximumLength: 262_144) { data, _, complete, error in
            guard !self.isClosed else { return }
            if error != nil { return self.close() }
            if !self.isAnswered {
                // Trình duyệt bỏ trong lúc chờ.
                if complete { return self.close() }
                self.held.append(data ?? Data())
                self.isHolding = true
                return
            }
            if data?.isEmpty == false { self.prove() }
            self.toFar(data, complete)
        }
    }

    private func toFar(_ data: Data?, _ complete: Bool) {
        guard let far else { return close() }
        lastMove = Date()
        sent += data?.count ?? 0
        far.send(content: data, contentContext: complete ? .finalMessage : .defaultMessage, isComplete: true, completion: .contentProcessed { error in
            if let error { return self.broke(far, Self.reason(error)) }
            if complete { self.endOne() } else if !self.isClosed { self.readNear() }
        })
    }

    private func readFar(_ from: NWConnection) {
        from.receive(minimumIncompleteLength: 1, maximumLength: 262_144) { data, _, complete, error in
            guard !self.isClosed else { return }
            if let error { return self.broke(from, Self.reason(error)) }
            self.toNear(data, complete, from)
        }
    }

    private func toNear(_ data: Data?, _ complete: Bool, _ from: NWConnection) {
        lastMove = Date()
        got += data?.count ?? 0
        // Máy chủ (hay bộ lọc) đóng khi trình duyệt chưa kịp gửi gì.
        if complete { judge("bị đóng") }
        near.send(content: data, contentContext: complete ? .finalMessage : .defaultMessage, isComplete: true, completion: .contentProcessed { error in
            if error != nil { return self.close() }
            if complete { self.endOne() } else if !self.isClosed { self.readFar(from) }
        })
    }

    private func endOne() {
        finished += 1
        if finished == 2 { close() }
    }
}
