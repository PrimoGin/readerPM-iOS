import Foundation
import Network

/// Máy chủ web nhỏ chỉ nghe trong chính iPhone, để đưa cho VLC luồng đã làm sạch hoặc file còn đang tải.
final class LocalServer: @unchecked Sendable {
    struct Answer: Sendable {
        var status = 200
        var type = "text/plain"
        var body = Data()
        /// Có thì gửi dần từ đây, bỏ qua `body`.
        var stream: Stream?
        var etag: String?
    }

    /// File lớn, đọc tới đâu gửi tới đó.
    struct Stream: Sendable {
        let size: Int64
        /// Từ byte nào, tối đa bao nhiêu byte. Trả trống là hết.
        let read: @Sendable (Int64, Int) async throws -> Data
        var close: @Sendable () -> Void = {}
    }

    private let handler: @Sendable (String) async throws -> Answer
    private var port: LocalPort!

    init(_ handler: @escaping @Sendable (String) async throws -> Answer) {
        self.handler = handler
        port = LocalPort("readerpm.server") { [weak self] in self?.serve($0) }
    }

    /// Mở nếu chưa mở; trả về số cổng.
    func start() async throws -> UInt16 { try await port.start() }

    // MARK: - Trả lời

    private func serve(_ link: NWConnection) {
        link.start(queue: port.queue)
        read(link, Data())
    }

    /// Yêu cầu có phần thân (POST) thì phải nhận hết rồi mới trả lời, không thì bên gọi báo mất kết nối.
    private static func isWhole(_ all: Data, _ end: Range<Data.Index>) -> Bool {
        let head = String(decoding: all[all.startIndex..<end.lowerBound], as: UTF8.self).lowercased()
        guard let line = head.components(separatedBy: "\r\n").first(where: { $0.hasPrefix("content-length:") }),
              let length = Int(line.dropFirst(15).trimmingCharacters(in: .whitespaces)) else { return true }
        return all.distance(from: end.upperBound, to: all.endIndex) >= length
    }

    private func read(_ link: NWConnection, _ have: Data) {
        link.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, complete, error in
            var all = have
            if let data { all.append(data) }
            if let end = all.range(of: Data("\r\n\r\n".utf8)), complete || error != nil || all.count > 65_536 || Self.isWhole(all, end) {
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
        guard words.count >= 2, ["GET", "HEAD", "POST"].contains(words[0]) else { return link.cancel() }
        let range = lines.dropFirst().first { $0.lowercased().hasPrefix("range:") }
        let handler = handler
        Task {
            var reply: Answer
            do { reply = try await handler(words[1]) } catch { reply = Answer(status: 502) }
            if let stream = reply.stream {
                let (from, to) = range.flatMap { Self.span($0, total: Int(stream.size)) } ?? (0, Int(stream.size) - 1)
                let head = "HTTP/1.1 \(range == nil ? "200 OK" : "206 Partial Content")\r\nContent-Type: \(reply.type)\r\nAccept-Ranges: bytes\r\n"
                    + (range == nil ? "" : "Content-Range: bytes \(from)-\(to)/\(stream.size)\r\n")
                    + "Content-Length: \(to - from + 1)\r\nConnection: close\r\n\r\n"
                if words[0] == "HEAD" { return self.send(link, Data(head.utf8), Data()) }
                return Self.pour(link, Data(head.utf8), stream, Int64(from), Int64(to))
            }
            var extra = reply.etag.map { "ETag: \($0)\r\n" } ?? ""
            let total = reply.body.count
            if reply.status == 200, let range, let (from, to) = Self.span(range, total: total), from > 0 || to < total - 1 {
                reply.status = 206
                extra += "Content-Range: bytes \(from)-\(to)/\(total)\r\n"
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

    private static func pour(_ link: NWConnection, _ head: Data, _ stream: Stream, _ from: Int64, _ to: Int64) {
        let work = Task {
            defer {
                stream.close()
                link.cancel()
            }
            do {
                try await push(link, head)
                var at = from
                while at <= to {
                    let data = try await stream.read(at, Int(min(262_144, to - at + 1)))
                    guard !data.isEmpty else { return }
                    try await push(link, data)
                    at += Int64(data.count)
                }
                // Để bên nhận lấy nốt phần cuối rồi mới đóng.
                try await Task.sleep(for: .seconds(5))
            } catch {}
        }
        // Trình phát tua hoặc đóng phim thì cắt kết nối: thôi đọc ngay.
        link.receive(minimumIncompleteLength: 1, maximumLength: 1024) { _, _, _, _ in work.cancel() }
    }

    private static func push(_ link: NWConnection, _ data: Data) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            link.send(content: data, completion: .contentProcessed { error in
                if let error { done.resume(throwing: error) } else { done.resume() }
            })
        }
    }

    /// "Range: bytes=100-" hoặc "bytes=100-199".
    static func span(_ header: String, total: Int) -> (Int, Int)? {
        guard total > 0, let m = header.firstMatch(of: #/bytes=(\d+)-(\d*)/#), let from = Int(m.1), from < total else { return nil }
        let to = min(Int(m.2) ?? total - 1, total - 1)
        return to >= from ? (from, to) : nil
    }
}
