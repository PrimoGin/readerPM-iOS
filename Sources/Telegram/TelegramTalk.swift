import Foundation
import Observation
import UIKit

/// Một chat đang mở: các tin, tin cũ hơn, tin mới tới, gửi, xoá, chuyển tiếp. Phần sau của `TgChatActivity`.
@MainActor
@Observable
final class TelegramTalk {
    let chat: Int64
    let topic: Int64?
    /// Mới nhất đứng đầu.
    private(set) var messages: [TelegramMessage] = []
    /// Các tin được trả lời nằm ngoài phần đã tải.
    private(set) var quoted: [Int64: TelegramMessage] = [:]
    private(set) var isLoading = false
    /// Đã tới tin đầu tiên của chat.
    private(set) var reachedStart = false
    /// Đang thấy tới tin mới nhất (nhảy tới tin cũ thì chưa).
    private(set) var reachedEnd = true
    private(set) var error: String?
    /// Tin vừa nhảy tới, tô sáng một lúc.
    private(set) var marked: Int64 = 0

    @ObservationIgnored private var asking: Set<Int64> = []
    @ObservationIgnored private var isShown = false
    /// Đổi mỗi lần nhảy chỗ, để kết quả của lần hỏi cũ bị bỏ.
    @ObservationIgnored private var round = 0

    private static let page = 40
    private var link: TelegramLink { .shared }
    private var model: TelegramModel { .shared }

    init(chat: Int64, topic: Int64?) {
        self.chat = chat
        self.topic = topic
    }

    // MARK: - Mở, đóng

    func appeared(at message: Int64) async {
        isShown = true
        model.follow(self)
        link.tell(["@type": "openChat", "chat_id": chat])
        if messages.isEmpty { if message != 0 { await jump(to: message) } else { await newest() } }
        markRead()
    }

    func disappeared() {
        isShown = false
        link.tell(["@type": "closeChat", "chat_id": chat])
    }

    // MARK: - Tải tin

    /// `from` bằng 0 là từ tin mới nhất.
    private func history(from: Int64, offset: Int = 0) async throws -> [TelegramMessage] {
        var request: JSONMap = ["@type": topic == nil ? "getChatHistory" : "getForumTopicHistory", "chat_id": chat, "from_message_id": from,
                                "offset": offset, "limit": Self.page]
        if let topic { request["forum_topic_id"] = topic } else { request["only_local"] = false }
        return try await link.ask(request).map.list("messages").compactMap { TelegramMessage($0) }
    }

    func newest() async {
        round += 1
        let mine = round
        isLoading = true
        error = nil
        do {
            // Lần hỏi đầu Telegram hay trả vài tin có sẵn trong máy: hỏi tiếp cho đủ một màn.
            var got: [TelegramMessage] = []
            var ended = false
            for _ in 0..<6 {
                let more = try await history(from: got.last?.id ?? 0)
                let had = Set(got.map(\.id))
                let new = more.filter { !had.contains($0.id) }
                if new.isEmpty { ended = true; break }
                got += new
                if got.count >= 20 { break }
            }
            guard mine == round else { return }
            messages = got.sorted { $0.id > $1.id }
            reachedStart = ended
            reachedEnd = true
        } catch {
            guard mine == round else { return }
            self.error = errorText(error)
        }
        isLoading = false
        fetchQuotes()
    }

    func older() async {
        guard !isLoading, !reachedStart, let last = messages.last else { return }
        let mine = round
        isLoading = true
        error = nil
        do {
            let had = Set(messages.map(\.id))
            let new = try await history(from: last.id).filter { !had.contains($0.id) }
            guard mine == round else { return }
            if new.isEmpty { reachedStart = true } else { messages = (messages + new).sorted { $0.id > $1.id } }
        } catch {
            guard mine == round else { return }
            self.error = errorText(error)
        }
        isLoading = false
        fetchQuotes()
    }

    /// Đang ở giữa chat: tải các tin mới hơn.
    func newer() async {
        guard !isLoading, !reachedEnd, let first = messages.first else { return }
        let mine = round
        isLoading = true
        do {
            let had = Set(messages.map(\.id))
            let new = try await history(from: first.id, offset: 1 - Self.page).filter { !had.contains($0.id) }
            guard mine == round else { return }
            if new.isEmpty { reachedEnd = true } else { messages = (new + messages).sorted { $0.id > $1.id } }
        } catch {
            guard mine == round else { return }
            self.error = errorText(error)
        }
        isLoading = false
        fetchQuotes()
        markRead()
    }

    /// Tới một tin bất kỳ; chưa tải thì tải các tin quanh nó.
    func jump(to id: Int64) async {
        if !messages.contains(where: { $0.id == id }) {
            round += 1
            let mine = round
            isLoading = true
            error = nil
            do {
                let got = try await history(from: id, offset: -Self.page / 2)
                guard mine == round else { return }
                guard !got.isEmpty else { throw NasError("Tin này không còn.") }
                messages = got.sorted { $0.id > $1.id }
                reachedStart = false
                reachedEnd = false
            } catch {
                guard mine == round else { return }
                self.error = errorText(error)
            }
            isLoading = false
            fetchQuotes()
        }
        marked = id
        Task {
            try? await Task.sleep(for: .seconds(2))
            if marked == id { marked = 0 }
        }
    }

    func message(_ id: Int64) -> TelegramMessage? { messages.first { $0.id == id } ?? quoted[id] }

    private func fetchQuotes() {
        let known = Set(messages.map(\.id))
        let missing = Set(messages.map(\.replyTo)).subtracting(known).subtracting(quoted.keys).subtracting(asking).subtracting([0])
        for id in missing {
            asking.insert(id)
            Task {
                if let map = try? await link.ask(["@type": "getMessage", "chat_id": chat, "message_id": id]).map, let got = TelegramMessage(map) { quoted[id] = got }
            }
        }
    }

    private func markRead() {
        guard isShown, reachedEnd, UIApplication.shared.applicationState == .active else { return }
        let new = messages.prefix(30).filter { !$0.isMine && $0.delivery == .sent }.map(\.id)
        guard !new.isEmpty else { return }
        link.tell(["@type": "viewMessages", "chat_id": chat, "message_ids": new, "force_read": true])
    }

    // MARK: - Tin mới tới

    func received(_ reply: TelegramReply) {
        let map = reply.map
        switch reply.type {
        case "updateNewMessage":
            guard let raw = map.object("message"), let new = TelegramMessage(raw), belongs(new), reachedEnd else { return }
            put(new)
            fetchQuotes()
            markRead()
        case "updateMessageSendSucceeded", "updateMessageSendFailed":
            // Gửi xong thì tin được đổi mã.
            guard let raw = map.object("message"), let new = TelegramMessage(raw), belongs(new) else { return }
            let old = map.number("old_message_id")
            messages.removeAll { $0.id == old }
            if reachedEnd { put(new) }
        case "updateDeleteMessages":
            guard map.number("chat_id") == chat, map.flag("is_permanent"), !map.flag("from_cache") else { return }
            let gone = Set((map["message_ids"] as? [NSNumber] ?? []).map(\.int64Value))
            messages.removeAll { gone.contains($0.id) }
        case "updateMessageContent":
            guard map.number("chat_id") == chat, let i = messages.firstIndex(where: { $0.id == map.number("message_id") }), let content = map.object("new_content") else { return }
            // Cần cả tin mới dựng lại được phim, file bên trong.
            let old = messages[i]
            messages[i].body = TelegramMessage.Body(content, media: TelegramMedia([
                "id": old.id, "chat_id": old.chatId, "date": Int64(old.date), "can_be_saved": old.canSave, "content": content,
            ]))
        case "updateMessageEdited":
            guard map.number("chat_id") == chat, let i = messages.firstIndex(where: { $0.id == map.number("message_id") }) else { return }
            messages[i].isEdited = map.number("edit_date") > 0
        default: break
        }
    }

    private func belongs(_ message: TelegramMessage) -> Bool { message.chatId == chat && (topic == nil || message.topicId == topic) }

    private func put(_ message: TelegramMessage) {
        messages.removeAll { $0.id == message.id }
        messages.insert(message, at: messages.firstIndex { $0.id < message.id } ?? messages.count)
    }

    // MARK: - Gửi

    private func send(_ content: JSONMap, replyTo: Int64) async throws {
        try await link.ask(Self.request(chat: chat, topic: topic, replyTo: replyTo, content))
        if !reachedEnd { await newest() }
    }

    static func request(chat: Int64, topic: Int64?, replyTo: Int64, _ content: JSONMap) -> JSONMap {
        var request: JSONMap = ["@type": "sendMessage", "chat_id": chat, "input_message_content": content]
        if let topic { request["topic_id"] = ["@type": "messageTopicForum", "forum_topic_id": topic] as JSONMap }
        if replyTo != 0 { request["reply_to"] = ["@type": "inputMessageReplyToMessage", "message_id": replyTo] as JSONMap }
        return request
    }

    static func words(_ text: String) -> JSONMap { ["@type": "formattedText", "text": text] }

    func send(_ text: String, replyTo: Int64) async throws {
        try await send(["@type": "inputMessageText", "text": Self.words(text), "clear_draft": true], replyTo: replyTo)
    }

    /// Gửi ảnh, phim hoặc file. Ảnh từ thư viện gửi dạng ảnh; còn lại Telegram tự nhận loại.
    func send(file: URL, asPhoto: Bool, caption: String, replyTo: Int64) async throws {
        let source: JSONMap = ["@type": "inputFileLocal", "path": file.path]
        if asPhoto, let image = UIImage(contentsOfFile: file.path) {
            let size: JSONMap = ["@type": "inputPhoto", "photo": source, "width": Int(image.size.width * image.scale), "height": Int(image.size.height * image.scale)]
            return try await send(["@type": "inputMessagePhoto", "photo": size, "caption": Self.words(caption)], replyTo: replyTo)
        }
        let document: JSONMap = ["@type": "inputDocument", "document": source, "disable_content_type_detection": false]
        try await send(["@type": "inputMessageDocument", "document": document, "caption": Self.words(caption)], replyTo: replyTo)
    }

    /// Gửi lại tin bị lỗi.
    func resend(_ message: TelegramMessage) async throws {
        try await link.ask(["@type": "resendMessages", "chat_id": chat, "message_ids": [message.id]])
        messages.removeAll { $0.id == message.id }
    }

    func join() async throws { try await link.ask(["@type": "joinChat", "chat_id": chat]) }

    // MARK: - Làm gì với một tin

    static func forward(_ message: TelegramMessage, to target: Int64) async throws {
        try await TelegramLink.shared.ask(["@type": "forwardMessages", "chat_id": target, "from_chat_id": message.chatId, "message_ids": [message.id],
                                           "send_copy": false, "remove_caption": false])
    }

    /// Xoá được cho mọi người không, chỉ cho mình không.
    static func deletion(of message: TelegramMessage) async -> (everyone: Bool, me: Bool) {
        guard let map = try? await TelegramLink.shared.ask(["@type": "getMessageProperties", "chat_id": message.chatId, "message_id": message.id]).map else { return (false, false) }
        return (map.flag("can_be_deleted_for_all_users"), map.flag("can_be_deleted_only_for_self"))
    }

    static func delete(_ message: TelegramMessage, forEveryone: Bool) async throws {
        try await TelegramLink.shared.ask(["@type": "deleteMessages", "chat_id": message.chatId, "message_ids": [message.id], "revoke": forEveryone])
    }

    /// Link của tin; `isPublic`: ai cũng mở được, nên PikPak tự tải được.
    static func address(chat: Int64, message: Int64) async throws -> (link: String, isPublic: Bool) {
        let map = try await TelegramLink.shared.ask(["@type": "getMessageLink", "chat_id": chat, "message_id": message, "media_timestamp": 0,
                                                     "for_album": false, "in_message_thread": false]).map
        return (map.text("link"), map.flag("is_public"))
    }

    func search(_ words: String) async throws -> [TelegramMessage] {
        var request: JSONMap = ["@type": "searchChatMessages", "chat_id": chat, "query": words, "from_message_id": 0, "offset": 0, "limit": 60,
                                "filter": ["@type": "searchMessagesFilterEmpty"] as JSONMap]
        if let topic { request["topic_id"] = ["@type": "messageTopicForum", "forum_topic_id": topic] as JSONMap }
        return try await link.ask(request).map.list("messages").compactMap { TelegramMessage($0) }
    }

    #if DEBUG
    /// Chat mẫu để chụp màn hình khi không có tài khoản.
    init(sample: [JSONMap]) {
        chat = 1
        topic = nil
        messages = sample.compactMap { TelegramMessage($0) }.sorted { $0.id > $1.id }
        reachedStart = true
    }
    #endif
}

/// File Telegram tải để mở ngay trong app: tiến độ, dừng, và danh sách "Đã tải". Phần sau của `TgFilesActivity`.
@MainActor
@Observable
final class TelegramGets {
    static let shared = TelegramGets()

    enum State: Equatable {
        case none
        case loading(Double)
        case ready(URL)
    }

    private var loading: [Int32: Double] = [:]
    private(set) var error: String?
    /// Đổi khi có file vừa xong hoặc vừa xoá, để các dòng đọc lại trạng thái.
    private var stamp = 0
    /// Tin có file đã tải, mới nhất đứng đầu.
    private(set) var history = UserDefaults.standard.stringArray(forKey: "telegram.got") ?? []

    @ObservationIgnored private var tasks: [Int32: Task<Void, Never>] = [:]

    func state(_ media: TelegramMedia) -> State {
        _ = stamp
        if let share = loading[media.file] { return .loading(share) }
        if let file = TelegramLink.shared.file(media.file), file.isDone, FileManager.default.fileExists(atPath: file.path) { return .ready(URL(filePath: file.path)) }
        return .none
    }

    func start(_ media: TelegramMedia, then done: @escaping @MainActor (URL) -> Void) {
        guard tasks[media.file] == nil else { return }
        let meter = DownloadMeter()
        loading[media.file] = 0
        error = nil
        let watch = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(400))
                let now = meter.now
                if loading[media.file] != nil, now.size > 0 { loading[media.file] = min(1, Double(now.bytes) / Double(now.size)) }
            }
        }
        tasks[media.file] = Task {
            defer {
                watch.cancel()
                loading[media.file] = nil
                tasks[media.file] = nil
                stamp += 1
            }
            do {
                let url = try await TelegramFiles.shared.whole(media.file, meter: meter)
                remember(media.id)
                done(url)
            } catch is CancellationError {} catch { self.error = errorText(error) }
        }
    }

    func stop(_ media: TelegramMedia) { tasks[media.file]?.cancel() }

    func forget(_ media: TelegramMedia) async {
        _ = try? await TelegramLink.shared.ask(["@type": "deleteFile", "file_id": media.file], seconds: 10)
        history.removeAll { $0 == media.id }
        UserDefaults.standard.set(history, forKey: "telegram.got")
        stamp += 1
    }

    private func remember(_ id: String) {
        history.removeAll { $0 == id }
        history.insert(id, at: 0)
        history = Array(history.prefix(200))
        UserDefaults.standard.set(history, forKey: "telegram.got")
    }
}
