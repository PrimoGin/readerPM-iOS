import Foundation
import Network

/// Máy chủ web nhỏ chỉ nghe trong chính iPhone (127.0.0.1), để đưa cho VLC luồng đã làm sạch.
final class LocalServer: @unchecked Sendable {
    struct Answer: Sendable {
        var status = 200
        var type = "text/plain"
        var body = Data()
    }

    /// Báo kết quả mở cổng đúng một lần; chỉ đụng tới trên `queue`.
    private final class Report: @unchecked Sendable {
        private var tell: ((Result<UInt16, Error>) -> Void)?
        init(_ tell: ((Result<UInt16, Error>) -> Void)?) { self.tell = tell }
        var isWaiting: Bool { tell != nil }
        func finish(_ result: Result<UInt16, Error>) {
            tell?(result)
            tell = nil
        }
    }

    private let queue = DispatchQueue(label: "readerpm.server")
    private let handler: @Sendable (String) async throws -> Answer
    // Những biến dưới chỉ đụng tới trên `queue`.
    private var listener: NWListener?
    private var port = NWEndpoint.Port.any
    private var restarts = 0

    init(_ handler: @escaping @Sendable (String) async throws -> Answer) { self.handler = handler }

    /// Mở nếu chưa mở; trả về số cổng.
    func start() async throws -> UInt16 {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<UInt16, Error>) in
            queue.async { self.listen { done.resume(with: $0) } }
        }
    }

    private func listen(_ report: ((Result<UInt16, Error>) -> Void)?) {
        if let listener, case .ready = listener.state, let port = listener.port {
            report?(.success(port.rawValue))
            return
        }
        listener?.stateUpdateHandler = nil
        listener?.cancel()
        listener = nil

        let once = Report(report)
        do {
            let rules = NWParameters.tcp
            rules.allowLocalEndpointReuse = true
            rules.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: port)
            let made = try NWListener(using: rules)
            made.newConnectionHandler = { [weak self] in self?.serve($0) }
            made.stateUpdateHandler = { [weak self, weak made] state in
                guard let self, let made, made === self.listener else { return }
                switch state {
                case .ready:
                    self.port = made.port ?? .any
                    self.restarts = 0
                    once.finish(.success(self.port.rawValue))
                case let .failed(error):
                    // iOS thu lại cổng khi app ngủ lâu: mở lại đúng cổng cũ để phim đang xem chạy tiếp.
                    made.cancel()
                    self.listener = nil
                    if once.isWaiting { self.port = .any }
                    once.finish(.failure(error))
                    self.restarts += 1
                    if self.port != .any && self.restarts < 6 {
                        self.queue.asyncAfter(deadline: .now() + 0.5) { if self.listener == nil { self.listen(nil) } }
                    }
                default:
                    break
                }
            }
            listener = made
            made.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 3) { once.finish(.failure(URLError(.timedOut))) }
        } catch {
            port = .any
            once.finish(.failure(error))
        }
    }

    // MARK: - Trả lời

    private func serve(_ link: NWConnection) {
        link.start(queue: queue)
        read(link, Data())
    }

    private func read(_ link: NWConnection, _ have: Data) {
        link.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, complete, error in
            var all = have
            if let data { all.append(data) }
            if let end = all.range(of: Data("\r\n\r\n".utf8)) {
                self?.answer(link, String(decoding: all[all.startIndex..<end.lowerBound], as: UTF8.self))
            } else if complete || error != nil || all.count > 65_536 {
                link.cancel()
            } else {
                self?.read(link, all)
            }
        }
    }

    private func answer(_ link: NWConnection, _ request: String) {
        let lines = request.components(separatedBy: "\r\n")
        let words = lines[0].split(separator: " ").map(String.init)
        guard words.count >= 2, words[0] == "GET" || words[0] == "HEAD" else { return link.cancel() }
        let range = lines.dropFirst().first { $0.lowercased().hasPrefix("range:") }
        let handler = handler
        Task {
            var reply: Answer
            do { reply = try await handler(words[1]) } catch { reply = Answer(status: 502) }
            var extra = ""
            let total = reply.body.count
            if reply.status == 200, let range, let (from, to) = Self.span(range, total: total), from > 0 || to < total - 1 {
                reply.status = 206
                extra = "Content-Range: bytes \(from)-\(to)/\(total)\r\n"
                reply.body = reply.body.dropFirst(from).prefix(to - from + 1)
            }
            let head = "HTTP/1.1 \(reply.status) \(reply.status < 300 ? "OK" : "Error")\r\nContent-Type: \(reply.type)\r\n"
                + "Content-Length: \(reply.body.count)\r\n\(extra)Cache-Control: no-store\r\nConnection: close\r\n\r\n"
            self.send(link, Data(head.utf8), words[0] == "HEAD" ? Data() : reply.body)
        }
    }

    private func send(_ link: NWConnection, _ head: Data, _ body: Data) {
        link.send(content: head, completion: .contentProcessed { _ in })
        // Bên nhận tự đóng khi đủ; đóng sớm từ đây có thể cắt mất phần cuối.
        link.send(content: body, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { error in
            if error != nil { return link.cancel() }
            link.receive(minimumIncompleteLength: 1, maximumLength: 1024) { _, _, _, _ in link.cancel() }
        })
    }

    /// "Range: bytes=100-" hoặc "bytes=100-199".
    static func span(_ header: String, total: Int) -> (Int, Int)? {
        guard total > 0, let m = header.firstMatch(of: #/bytes=(\d+)-(\d*)/#), let from = Int(m.1), from < total else { return nil }
        let to = min(Int(m.2) ?? total - 1, total - 1)
        return to >= from ? (from, to) : nil
    }
}
