import Foundation
import Network

/// Cổng nghe trong chính iPhone (127.0.0.1). iOS thu lại cổng khi app ngủ lâu thì mở lại đúng cổng cũ.
final class LocalPort: @unchecked Sendable {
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

    let queue: DispatchQueue
    private let serve: @Sendable (NWConnection) -> Void
    // Những biến dưới chỉ đụng tới trên `queue`.
    private var listener: NWListener?
    private var port = NWEndpoint.Port.any
    private var restarts = 0

    init(_ name: String, _ serve: @escaping @Sendable (NWConnection) -> Void) {
        queue = DispatchQueue(label: name)
        self.serve = serve
    }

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
}
