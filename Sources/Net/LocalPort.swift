import Foundation
import Network

/// Cổng nghe trong chính iPhone (127.0.0.1). iOS thu lại cổng khi app ngủ lâu thì mở lại, ưu tiên đúng cổng cũ.
final class LocalPort: @unchecked Sendable {
    typealias Tell = (Result<UInt16, Error>) -> Void

    let queue: DispatchQueue
    /// Trên máy thật iOS có lúc không cho mở lại cổng cũ ("Address already in use"): cổng đổi được thì lấy cổng khác.
    private let canMove: Bool
    private let serve: @Sendable (NWConnection) -> Void
    /// Cổng vừa mở hoặc vừa mở lại, có thể là số khác.
    private let opened: @Sendable (UInt16) -> Void
    // Những biến dưới chỉ đụng tới trên `queue`.
    private var listener: NWListener?
    private var port = NWEndpoint.Port.any
    private var restarts = 0
    private var isOpening = false
    private var waiting: [Tell] = []

    init(_ name: String, canMove: Bool = false, opened: @escaping @Sendable (UInt16) -> Void = { _ in },
         _ serve: @escaping @Sendable (NWConnection) -> Void) {
        queue = DispatchQueue(label: name)
        self.canMove = canMove
        self.opened = opened
        self.serve = serve
    }

    /// Mở nếu chưa mở; trả về số cổng.
    func start() async throws -> UInt16 {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<UInt16, Error>) in
            queue.async {
                if let listener = self.listener, case .ready = listener.state, let port = listener.port {
                    return done.resume(returning: port.rawValue)
                }
                self.open { done.resume(with: $0) }
            }
        }
    }

    /// Đóng rồi mở lại, dùng khi cổng còn báo là mở mà không ai nối vào được.
    func reopen() async throws -> UInt16 {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<UInt16, Error>) in
            queue.async { self.open { done.resume(with: $0) } }
        }
    }

    private func open(_ tell: Tell?) {
        if let tell { waiting.append(tell) }
        // Hai nơi cùng gọi thì chờ chung một lượt mở.
        guard !isOpening else { return }
        isOpening = true
        let ports = canMove && port != .any ? [port, .any] : [port]
        guard let old = listener else { return bind(ports) }
        listener = nil
        let once = Once()
        let go: @Sendable () -> Void = { if once.take() { self.bind(ports) } }
        // Phải chờ cổng cũ đóng hẳn, không thì chính nó chiếm chỗ.
        old.stateUpdateHandler = { if case .cancelled = $0 { go() } }
        old.cancel()
        queue.asyncAfter(deadline: .now() + 0.5) { go() }
    }

    private func finish(_ result: Result<UInt16, Error>) {
        isOpening = false
        let all = waiting
        waiting = []
        all.forEach { $0(result) }
    }

    private func bind(_ ports: [NWEndpoint.Port], _ problem: Error = URLError(.cannotConnectToHost)) {
        guard let want = ports.first else {
            let isAwaited = !waiting.isEmpty
            if isAwaited { port = .any }
            finish(.failure(problem))
            restarts += 1
            if !isAwaited && restarts < 6 {
                queue.asyncAfter(deadline: .now() + 0.5) { if self.listener == nil { self.open(nil) } }
            }
            return
        }
        let once = Once()
        do {
            let rules = NWParameters.tcp
            rules.allowLocalEndpointReuse = true
            rules.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: want)
            let made = try NWListener(using: rules)
            let fail: @Sendable (Error) -> Void = { error in
                guard once.take() else { return }
                made.stateUpdateHandler = nil
                made.cancel()
                if self.listener === made { self.listener = nil }
                self.bind(Array(ports.dropFirst()), error)
            }
            made.newConnectionHandler = { [weak self] in self?.serve($0) }
            made.stateUpdateHandler = { [weak self, weak made] state in
                guard let self, let made, made === self.listener else { return }
                switch state {
                case .ready:
                    guard once.take() else { return }
                    // Thay luôn cả khối này: `fail` giữ chặt cổng, để lại thì cổng không bao giờ đóng.
                    made.stateUpdateHandler = { [weak self, weak made] state in
                        if case .failed = state, let made { self?.lost(made) }
                    }
                    self.port = made.port ?? .any
                    self.restarts = 0
                    self.finish(.success(self.port.rawValue))
                    self.opened(self.port.rawValue)
                case let .failed(error):
                    fail(error)
                default:
                    break
                }
            }
            listener = made
            made.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 2) { fail(URLError(.timedOut)) }
        } catch {
            bind(Array(ports.dropFirst()), error)
        }
    }

    /// Đang chạy thì bị iOS thu cổng: mở lại để phim, trang đang xem chạy tiếp.
    private func lost(_ old: NWListener) {
        old.cancel()
        guard old === listener else { return }
        listener = nil
        queue.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            if let self, self.listener == nil { self.open(nil) }
        }
    }

    deinit { listener?.cancel() }

    #if DEBUG
    /// Giả cảnh iOS thu cổng mà không báo.
    func loseForTest() async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            queue.async {
                self.listener?.stateUpdateHandler = { if case .cancelled = $0 { done.resume() } }
                self.listener?.cancel()
            }
        }
    }
    #endif
}
