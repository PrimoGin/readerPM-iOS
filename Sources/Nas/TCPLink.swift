import Foundation
import Network

/// Kết nối TCP nhỏ gọn: dò máy có trả lời không, và làm đường truyền cho FTP.
final class TCPLink: @unchecked Sendable {
    /// Cờ dùng một lần; chỉ đụng tới trên `queue` nên không cần khoá.
    private final class Once: @unchecked Sendable {
        private var used = false
        func take() -> Bool {
            if used { return false }
            used = true
            return true
        }
    }

    private let connection: NWConnection
    private let queue = DispatchQueue(label: "readerpm.tcp")
    private var buffer = Data()

    init(host: String, port: Int) {
        connection = NWConnection(
            host: NWEndpoint.Host(host),
            port: NWEndpoint.Port(rawValue: UInt16(clamping: port)) ?? 1,
            using: .tcp
        )
    }

    func open(timeout: Double) async throws {
        let connection = connection
        let queue = queue
        let once = Once()
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if once.take() { done.resume() }
                case let .failed(error):
                    if once.take() { done.resume(throwing: error) }
                case let .waiting(error):
                    // Máy có đó nhưng cổng đóng: khỏi chờ hết giờ.
                    if case .posix(.ECONNREFUSED) = error, once.take() {
                        done.resume(throwing: error)
                        connection.cancel()
                    }
                case .cancelled:
                    if once.take() { done.resume(throwing: CancellationError()) }
                default:
                    break
                }
            }
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeout) {
                guard once.take() else { return }
                let denied = connection.currentPath?.unsatisfiedReason == .localNetworkDenied
                done.resume(throwing: denied ? NasError(TCPLink.deniedText) : NasError("Máy không trả lời"))
                connection.cancel()
            }
        }
    }

    static let deniedText =
        "iPhone đang chặn app vào mạng nhà. Vào Cài đặt → Quyền riêng tư & Bảo mật → Mạng cục bộ, bật readerPM."

    func close() { connection.cancel() }

    func send(_ text: String) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            connection.send(content: Data(text.utf8), completion: .contentProcessed { error in
                if let error { done.resume(throwing: error) } else { done.resume() }
            })
        }
    }

    /// Mẻ dữ liệu kế tiếp; `nil` là bên kia đã gửi hết.
    private func receive(timeout: Double = 20) async throws -> Data? {
        let connection = connection
        let queue = queue
        let once = Once()
        return try await withCheckedThrowingContinuation { (done: CheckedContinuation<Data?, Error>) in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 262_144) { data, _, complete, error in
                guard once.take() else { return }
                if let data, !data.isEmpty {
                    done.resume(returning: data)
                } else if let error {
                    done.resume(throwing: error)
                } else {
                    done.resume(returning: complete ? nil : Data())
                }
            }
            queue.asyncAfter(deadline: .now() + timeout) {
                guard once.take() else { return }
                done.resume(throwing: NasError("NAS ngừng trả lời giữa chừng"))
                connection.cancel()
            }
        }
    }

    func line() async throws -> String {
        while true {
            if let end = buffer.firstIndex(of: 10) {
                let raw = buffer[buffer.startIndex..<end]
                buffer = Data(buffer[buffer.index(after: end)...])
                return String(decoding: raw, as: UTF8.self).trimmingCharacters(in: .newlines)
            }
            guard let more = try await receive() else { throw NasError("NAS đóng kết nối") }
            buffer.append(more)
        }
    }

    /// Mẻ dữ liệu kế tiếp cho file lớn; `nil` là hết.
    func chunk() async throws -> Data? {
        guard buffer.isEmpty else {
            defer { buffer = Data() }
            return buffer
        }
        return try await receive()
    }

    func readToEnd() async throws -> Data {
        var all = buffer
        buffer = Data()
        while let more = try await receive() { all.append(more) }
        return all
    }

    static func answers(_ host: String, _ port: Int, timeout: Double) async throws -> Bool {
        guard !host.isEmpty else { return false }
        let link = TCPLink(host: host, port: port)
        defer { link.close() }
        do {
            try await link.open(timeout: timeout)
            return true
        } catch let error as NasError where error.text == deniedText {
            throw error
        } catch {
            return false
        }
    }
}
