import Foundation
import Libs

struct TelegramError: LocalizedError {
    let code: Int64
    let raw: String

    var errorDescription: String? {
        if raw.contains("PHONE_NUMBER_INVALID") { return "Số điện thoại không đúng." }
        if raw.contains("PHONE_CODE_INVALID") { return "Mã xác nhận không đúng." }
        if raw.contains("PHONE_CODE_EXPIRED") { return "Mã đã hết hạn, anh bấm gửi lại nhé." }
        if raw.contains("PASSWORD_HASH_INVALID") { return "Mật khẩu 2 lớp không đúng." }
        if raw.contains("API_ID_INVALID") || raw.contains("API_ID_PUBLISHED_FLOOD") || raw.contains("api_id") { return "API ID hoặc API hash không đúng." }
        if raw.hasPrefix("Too Many Requests") || raw.contains("FLOOD_WAIT") { return "Telegram tạm chặn vì thử quá nhiều lần, anh đợi một lúc rồi thử lại." }
        if raw.contains("WRITE_FORBIDDEN") || raw.contains("no write access") || raw.lowercased().contains("not enough rights to send") { return "Anh không được nhắn vào chat này." }
        if raw.contains("_FORBIDDEN") && raw.contains("SEND") { return "Chat này không cho gửi loại nội dung đó." }
        if raw.contains("PROTECTED") || raw.contains("can't be forwarded") { return "Chat này chặn chuyển tiếp nội dung." }
        if raw.contains("USER_IS_BLOCKED") { return "Người này đã chặn anh." }
        if raw.contains("SLOWMODE") { return "Nhóm đang bật chế độ chậm, anh đợi một lúc rồi gửi lại." }
        return raw.isEmpty ? "Telegram báo lỗi \(code)." : raw
    }
}

/// Một tin của TDLib, đã đọc từ JSON.
struct TelegramReply: @unchecked Sendable {
    let map: JSONMap
    var type: String { map.text("@type") }
}

/// Một file theo TDLib: đang có tới đâu trên máy.
struct TelegramFile: Sendable {
    let id: Int32
    let size: Int64
    let path: String
    let isDone: Bool
    let isActive: Bool
    let downloaded: Int64

    init?(_ map: JSONMap?) {
        guard let map, map.number("id") != 0 else { return nil }
        id = Int32(clamping: map.number("id"))
        size = max(map.number("size"), map.number("expected_size"))
        let local = map.object("local") ?? [:]
        path = local.text("path")
        isDone = local.flag("is_downloading_completed")
        isActive = local.flag("is_downloading_active")
        downloaded = local.number("downloaded_size")
    }
}

/// Đường nối tới TDLib: gửi JSON đi, một luồng riêng nhận JSON về.
final class TelegramLink: @unchecked Sendable {
    static let shared = TelegramLink()

    /// Các tin không phải trả lời, gom khoảng 0,1 giây một lần. Đặt trước khi `open`.
    var onUpdates: (@MainActor ([TelegramReply]) -> Void)?

    private let lock = NSLock()
    private var client: Int32 = 0
    private var isListening = false
    private var number = 0
    private var waiting: [String: CheckedContinuation<TelegramReply, Error>] = [:]
    private var pending: [TelegramReply] = []
    private var files: [Int32: TelegramFile] = [:]

    /// Mở một phiên mới; phiên cũ (nếu có) không còn được nghe nữa.
    func open() {
        lock.lock()
        client = td_create_client_id()
        files = [:]
        let first = !isListening
        isListening = true
        lock.unlock()
        if first {
            _ = td_execute(#"{"@type":"setLogVerbosityLevel","new_verbosity_level":0}"#)
            let thread = Thread { [self] in listen() }
            thread.name = "telegram"
            thread.stackSize = 1 << 20
            thread.start()
        }
        // TDLib chỉ bắt đầu trả lời sau yêu cầu đầu tiên.
        tell(["@type": "getOption", "name": "version"])
    }

    /// Gửi, không cần trả lời.
    func tell(_ request: JSONMap) {
        lock.lock()
        let to = client
        lock.unlock()
        guard to != 0, let data = try? JSONSerialization.data(withJSONObject: request) else { return }
        td_send(to, String(decoding: data, as: UTF8.self))
    }

    @discardableResult
    func ask(_ request: JSONMap, seconds: Double = 60) async throws -> TelegramReply {
        let (id, to) = lock.withLock { () -> (String, Int32) in
            number += 1
            return ("\(number)", client)
        }
        guard to != 0 else { throw NasError("Telegram chưa mở.") }
        var full = request
        full["@extra"] = id
        let text = String(decoding: try JSONSerialization.data(withJSONObject: full), as: UTF8.self)
        let timer = Task { [self] in
            try await Task.sleep(for: .seconds(seconds))
            take(id)?.resume(throwing: NasError("Telegram không trả lời. Anh xem mạng có vào được Telegram không."))
        }
        defer { timer.cancel() }
        return try await withCheckedThrowingContinuation { done in
            lock.lock()
            waiting[id] = done
            lock.unlock()
            td_send(to, text)
        }
    }

    func file(_ id: Int32) -> TelegramFile? {
        lock.lock()
        defer { lock.unlock() }
        return files[id]
    }

    func remember(_ file: TelegramFile) {
        lock.lock()
        files[file.id] = file
        lock.unlock()
    }

    private func take(_ id: String) -> CheckedContinuation<TelegramReply, Error>? {
        lock.lock()
        defer { lock.unlock() }
        return waiting.removeValue(forKey: id)
    }

    private func listen() {
        while true {
            autoreleasepool {
                guard let raw = td_receive(2) else { return }
                let data = Data(bytes: raw, count: strlen(raw))
                guard let map = (try? JSONSerialization.jsonObject(with: data)) as? JSONMap else { return }
                let reply = TelegramReply(map: map)
                if let id = map["@extra"] as? String {
                    if reply.type == "file", let file = TelegramFile(map) { remember(file) }
                    guard let done = take(id) else { return }
                    if reply.type == "error" {
                        done.resume(throwing: TelegramError(code: map.number("code"), raw: map.text("message")))
                    } else {
                        done.resume(returning: reply)
                    }
                    return
                }
                lock.lock()
                let isMine = map.number("@client_id") == Int64(client)
                lock.unlock()
                guard isMine else { return }
                if reply.type == "updateFile" {
                    if let file = TelegramFile(map.object("file")) { remember(file) }
                    return
                }
                deliver(reply)
            }
        }
    }

    private func deliver(_ reply: TelegramReply) {
        lock.lock()
        pending.append(reply)
        let first = pending.count == 1
        lock.unlock()
        guard first else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [self] in
            lock.lock()
            let all = pending
            pending = []
            lock.unlock()
            MainActor.assumeIsolated { onUpdates?(all) }
        }
    }
}
