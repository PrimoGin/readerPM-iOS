import Foundation
import Observation
import UIKit

/// Một chat, nhóm hoặc kênh.
struct TelegramChat: Identifiable, Equatable {
    enum Kind { case channel, group, person }

    let id: Int64
    var title: String
    var kind: Kind
    var supergroup: Int64 = 0
    var order: Int64 = 0
    var isPinned = false
    var preview = ""
    var date: Double = 0
    var photo: Int32 = 0
    var mini: Data?
    var unread = 0
    /// Tin cuối cùng người kia đã đọc.
    var readOutbox: Int64 = 0
    /// Người trong chat riêng.
    var user: Int64 = 0
    /// Mọi thành viên có được nhắn không.
    var allowsText = true
}

/// Một tin có phim, ảnh hoặc file.
struct TelegramMedia: Identifiable, Hashable, Sendable {
    enum Kind: Sendable { case video, photo, file }

    let kind: Kind
    let chatId: Int64
    let messageId: Int64
    /// Tên file; phim gửi không kèm tên thì lấy dòng đầu của lời kèm.
    let name: String
    let title: String
    let size: Int64
    let seconds: Int64
    let date: Double
    let file: Int32
    let thumb: Int32
    let mini: Data?
    /// Ảnh đủ nét để xem trong bong bóng tin.
    let view: Int32
    /// Nhạc, tin nhắn thoại: bấm là phát.
    let isSound: Bool
    /// Kênh chặn lưu nội dung thì chỉ xem, không tải về.
    let canSave: Bool

    var id: String { "\(chatId):\(messageId)" }

    var detail: String {
        var parts: [String] = []
        if size > 0 { parts.append(PikPakFile.sizeText(size)) }
        if seconds > 0 { parts.append(clock(seconds * 1000)) }
        parts.append(Date(timeIntervalSince1970: date).formatted(date: .numeric, time: .omitted))
        return parts.joined(separator: " · ")
    }

    init?(_ message: JSONMap) {
        guard let content = message.object("content") else { return nil }
        chatId = message.number("chat_id")
        messageId = message.number("id")
        date = Double(message.number("date"))
        canSave = message["can_be_saved"] == nil || message.flag("can_be_saved")
        let caption = (content.object("caption")?.text("text") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var name = "", mime = "", seconds: Int64 = 0, isVideo = false, isPhoto = false, isSound = false
        var file: JSONMap?, thumb: JSONMap?, mini: JSONMap?, view: JSONMap?
        switch content.text("@type") {
        case "messageVideo", "messageAnimation":
            let key = content.text("@type") == "messageVideo" ? "video" : "animation"
            let v = content.object(key) ?? [:]
            file = v.object(key)
            name = v.text("file_name")
            mime = v.text("mime_type")
            seconds = v.number("duration")
            thumb = v.object("thumbnail")?.object("file")
            mini = v.object("minithumbnail")
            isVideo = true
        case "messageDocument":
            let d = content.object("document") ?? [:]
            file = d.object("document")
            name = d.text("file_name")
            mime = d.text("mime_type")
            thumb = d.object("thumbnail")?.object("file")
            mini = d.object("minithumbnail")
            isVideo = mime.hasPrefix("video/") || PikPakFile.videoExtensions.contains((name as NSString).pathExtension.lowercased())
        case "messageAudio":
            let a = content.object("audio") ?? [:]
            file = a.object("audio")
            name = a.text("file_name")
            if name.isEmpty { name = a.text("performer") + " - " + a.text("title") + ".mp3" }
            seconds = a.number("duration")
            isSound = true
        case "messageVoiceNote":
            let v = content.object("voice_note") ?? [:]
            file = v.object("voice")
            name = "Tin nhắn thoại.ogg"
            seconds = v.number("duration")
            isSound = true
        case "messageVideoNote":
            let v = content.object("video_note") ?? [:]
            file = v.object("video")
            name = "Video tròn.mp4"
            seconds = v.number("duration")
            thumb = v.object("thumbnail")?.object("file")
            mini = v.object("minithumbnail")
            isVideo = true
        case "messagePhoto":
            let photo = content.object("photo") ?? [:]
            let sizes = photo.list("sizes").sorted { $0.number("width") < $1.number("width") }
            file = sizes.last?.object("photo")
            thumb = (sizes.first { $0.number("width") >= 240 } ?? sizes.last)?.object("photo")
            view = (sizes.first { $0.number("width") >= 700 } ?? sizes.last)?.object("photo")
            mini = photo.object("minithumbnail")
            isPhoto = true
        default:
            return nil
        }
        guard let got = TelegramFile(file) else { return nil }
        TelegramLink.shared.remember(got)
        let first = caption.split(whereSeparator: \.isNewline).first.map { String($0.prefix(120)) } ?? ""
        if name.isEmpty {
            let base = DownloadManager.safe(first.isEmpty ? "telegram \(message.number("id") >> 20)" : String(first.replacingOccurrences(of: ".", with: " ").prefix(80)))
            name = base + (isPhoto ? ".jpg" : mime.contains("webm") ? ".webm" : mime.contains("matroska") ? ".mkv" : ".mp4")
        }
        self.name = name
        title = first.count > 3 ? first : name
        kind = isPhoto ? .photo : isVideo ? .video : .file
        size = got.size
        self.seconds = seconds
        self.file = got.id
        self.thumb = TelegramFile(thumb)?.id ?? 0
        self.view = TelegramFile(view)?.id ?? self.thumb
        self.isSound = isSound
        self.mini = mini.flatMap { Data(base64Encoded: $0.text("data")) }
    }

    static func == (a: TelegramMedia, b: TelegramMedia) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// Đăng nhập Telegram, danh sách chat, tìm phim trong chat.
@MainActor
@Observable
final class TelegramModel {
    static let shared = TelegramModel()

    enum Stage: Equatable {
        case needsKeys
        case starting
        case phone
        case code(String)
        case password(String)
        /// Bước Telegram đòi mà app chưa làm được.
        case stuck(String)
        case ready
    }

    private(set) var stage: Stage
    private(set) var chats: [TelegramChat] = []
    private(set) var name = ""
    /// Đang nối, chờ mạng...; trống khi đã nối xong.
    private(set) var connection = ""
    private(set) var hasProxy = UserDefaults.standard.bool(forKey: "telegram.proxy")
    /// Lỗi lúc khởi động (sai API ID).
    private(set) var startError: String?

    @ObservationIgnored private var all: [Int64: TelegramChat] = [:]
    /// Nhóm có chủ đề.
    private var forums: Set<Int64> = []
    /// Nhóm, kênh: anh được làm gì trong đó.
    @ObservationIgnored private var rights: [Int64: Rights] = [:]
    @ObservationIgnored private var users: [Int64: String] = [:]
    /// Các màn chat đang mở, cần biết tin mới.
    @ObservationIgnored private var talks: [ObjectIdentifier: Weak] = [:]
    @ObservationIgnored private(set) var myId: Int64 = 0

    private struct Rights { var isChannel: Bool, status: String, posts: Bool, restrictedText: Bool }
    private struct Weak { weak var talk: TelegramTalk? }

    @ObservationIgnored private var isOpen = false
    @ObservationIgnored private var closes = false
    @ObservationIgnored private let pictures = NSCache<NSNumber, UIImage>()

    private static let idKey = "telegram.api_id", hashKey = "telegram.api_hash", lockKey = "telegram.database"
    private static let home = URL.applicationSupportDirectory.appending(path: "telegram")
    private var link: TelegramLink { .shared }

    /// Khoá API đã nhập, để đưa vào file đăng nhập.
    static var savedKeys: (id: Int, hash: String)? {
        guard let id = Keychain.string(idKey).flatMap({ Int($0) }), let hash = Keychain.string(hashKey) else { return nil }
        return (id, hash)
    }

    init() {
        stage = Keychain.string(Self.idKey) == nil || Keychain.string(Self.hashKey) == nil ? .needsKeys : .starting
        pictures.countLimit = 400
    }

    // MARK: - Mở, đăng nhập

    func open() {
        guard !isOpen, stage != .needsKeys else { return }
        isOpen = true
        stage = .starting
        link.onUpdates = { [weak self] in self?.received($0) }
        link.open()
    }

    func setKeys(id: String, hash: String) throws {
        let number = id.trimmingCharacters(in: .whitespaces), text = hash.trimmingCharacters(in: .whitespaces).lowercased()
        guard let value = Int32(number), value > 0 else { throw NasError("API ID là một dãy số.") }
        guard text.count == 32, text.allSatisfy(\.isHexDigit) else { throw NasError("API hash gồm đúng 32 ký tự 0-9 và a-f.") }
        try Keychain.set(number, for: Self.idKey)
        try Keychain.set(text, for: Self.hashKey)
        startError = nil
        stage = .starting
        isOpen = false
        open()
    }

    func sendPhone(_ typed: String) async throws {
        var phone = typed.filter { $0.isNumber || $0 == "+" }
        if phone.hasPrefix("00") { phone = "+" + phone.dropFirst(2) }
        if phone.hasPrefix("0") { phone = "+84" + phone.dropFirst() } // số Việt Nam gõ kiểu trong nước
        if !phone.hasPrefix("+") { phone = "+" + phone }
        guard phone.count >= 9 else { throw NasError("Số điện thoại chưa đủ.") }
        try await link.ask(["@type": "setAuthenticationPhoneNumber", "phone_number": phone])
    }

    func sendCode(_ code: String) async throws {
        try await link.ask(["@type": "checkAuthenticationCode", "code": code.trimmingCharacters(in: .whitespaces)])
    }

    func resendCode() async throws { try await link.ask(["@type": "resendAuthenticationCode"]) }

    func sendPassword(_ password: String) async throws {
        try await link.ask(["@type": "checkAuthenticationPassword", "password": password])
    }

    func logOut() async {
        // TDLib tự xoá dữ liệu của phiên rồi báo "đã đóng"; lúc đó app mở phiên mới để đăng nhập lại.
        _ = try? await link.ask(["@type": "logOut"])
    }

    /// Quên cả API ID: xoá phiên, dữ liệu và khoá.
    func forgetKeys() async {
        closes = true
        _ = try? await link.ask(["@type": "destroy"], seconds: 10)
        for key in [Self.idKey, Self.hashKey, Self.lockKey] { try? Keychain.set(nil as String?, for: key) }
        try? FileManager.default.removeItem(at: Self.home)
        clear()
        isOpen = false
        closes = false
        stage = .needsKeys
    }

    private func clear() {
        all = [:]
        chats = []
        forums = []
        rights = [:]
        users = [:]
        myId = 0
        name = ""
        connection = ""
    }

    /// Chờ tới khi vào được, dùng khi mở phim từ "Tiếp tục xem" lúc Telegram chưa mở.
    private func waitReady() async throws {
        open()
        for _ in 0..<150 {
            switch stage {
            case .ready: return
            case .starting: break
            default: throw NasError("Anh đăng nhập Telegram ở tab Thư viện trước nhé.")
            }
            try await Task.sleep(for: .milliseconds(200))
        }
        throw NasError("Chưa nối được Telegram. Anh xem mạng có vào được Telegram không.")
    }

    private func sendParameters() {
        let files = FileManager.default
        try? files.createDirectory(at: Self.home, withIntermediateDirectories: true)
        var home = Self.home
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? home.setResourceValues(values)
        // Dữ liệu trên máy được khoá bằng một chuỗi ngẫu nhiên nằm trong Keychain.
        var key = Keychain.string(Self.lockKey) ?? ""
        if key.isEmpty {
            key = Data((0..<32).map { _ in UInt8.random(in: 0...255) }).base64EncodedString()
            try? Keychain.set(key, for: Self.lockKey)
        }
        let request: JSONMap = [
            "@type": "setTdlibParameters", "use_test_dc": false,
            "database_directory": Self.home.appending(path: "db").path, "files_directory": Self.home.appending(path: "files").path,
            "database_encryption_key": key, "use_file_database": true, "use_chat_info_database": true, "use_message_database": true,
            "use_secret_chats": false, "api_id": Int(Keychain.string(Self.idKey) ?? "") ?? 0, "api_hash": Keychain.string(Self.hashKey) ?? "",
            "system_language_code": "vi", "device_model": "iPhone", "system_version": UIDevice.current.systemVersion,
            "application_version": "readerPM iOS",
        ]
        Task {
            do { try await link.ask(request) } catch {
                startError = errorText(error)
                // Dữ liệu cũ không mở được bằng khoá này: bỏ đi, đăng nhập lại.
                if (error as? TelegramError)?.code == 401 { await forgetKeys() } else { stage = .needsKeys; isOpen = false }
            }
        }
    }

    private func received(_ replies: [TelegramReply]) {
        var changed = false
        for reply in replies {
            let map = reply.map
            switch reply.type {
            case "updateAuthorizationState":
                authorize(map.object("authorization_state") ?? [:])
            case "updateConnectionState":
                switch map.object("state")?.text("@type") ?? "" {
                case "connectionStateWaitingForNetwork": connection = "Đang chờ mạng"
                case "connectionStateConnectingToProxy": connection = "Đang nối tới proxy"
                case "connectionStateConnecting": connection = "Đang nối tới Telegram"
                case "connectionStateUpdating": connection = "Đang cập nhật"
                default: connection = ""
                }
            case "updateNewChat":
                if let chat = map.object("chat") { add(chat) }
                changed = true
            case "updateChatTitle":
                all[map.number("chat_id")]?.title = map.text("title")
                changed = true
            case "updateChatPhoto":
                photo(map.object("photo"), of: map.number("chat_id"))
                changed = true
            case "updateChatLastMessage":
                let id = map.number("chat_id")
                last(map.object("last_message"), of: id)
                for position in map.list("positions") { place(position, of: id) }
                changed = true
            case "updateChatPosition":
                if let position = map.object("position") { place(position, of: map.number("chat_id")) }
                changed = true
            case "updateSupergroup":
                if let group = map.object("supergroup") {
                    let id = group.number("id")
                    if group.flag("is_forum") { forums.insert(id) } else if forums.contains(id) { forums.remove(id) }
                    let status = group.object("status") ?? [:]
                    rights[id] = Rights(isChannel: group.flag("is_channel"), status: status.text("@type"),
                                        posts: status.object("rights")?.flag("can_post_messages") ?? false,
                                        restrictedText: status.object("permissions")?.flag("can_send_basic_messages") ?? true)
                }
            case "updateUser":
                if let user = map.object("user") {
                    users[user.number("id")] = (user.text("first_name") + " " + user.text("last_name")).trimmingCharacters(in: .whitespaces)
                }
            case "updateChatReadInbox":
                all[map.number("chat_id")]?.unread = Int(map.number("unread_count"))
                changed = true
            case "updateChatReadOutbox":
                all[map.number("chat_id")]?.readOutbox = map.number("last_read_outbox_message_id")
                changed = true
            case "updateChatPermissions":
                all[map.number("chat_id")]?.allowsText = map.object("permissions")?.flag("can_send_basic_messages") ?? true
            case "updateNewMessage", "updateMessageSendSucceeded", "updateMessageSendFailed", "updateDeleteMessages", "updateMessageContent",
                 "updateMessageEdited":
                for one in talks.values { one.talk?.received(reply) }
            default: break
            }
        }
        if changed {
            chats = all.values.filter { $0.order != 0 }.sorted { $0.isPinned != $1.isPinned ? $0.isPinned : $0.order > $1.order }
        }
    }

    private func authorize(_ state: JSONMap) {
        switch state.text("@type") {
        case "authorizationStateWaitTdlibParameters": sendParameters()
        case "authorizationStateWaitPhoneNumber": stage = .phone
        case "authorizationStateWaitCode":
            let info = state.object("code_info") ?? [:]
            let phone = info.text("phone_number")
            let to = phone.isEmpty ? "" : " cho số +" + phone
            switch info.object("type")?.text("@type") ?? "" {
            case "authenticationCodeTypeTelegramMessage": stage = .code("Mã đã gửi vào app Telegram\(to), ở cuộc trò chuyện tên “Telegram”.")
            case "authenticationCodeTypeSms": stage = .code("Mã đã gửi qua tin nhắn SMS\(to).")
            case "authenticationCodeTypeCall": stage = .code("Telegram sẽ gọi điện đọc mã\(to).")
            default: stage = .code("Anh nhập mã Telegram vừa gửi\(to).")
            }
        case "authorizationStateWaitPassword": stage = .password(state.text("password_hint"))
        case "authorizationStateWaitEmailAddress", "authorizationStateWaitEmailCode":
            stage = .stuck("Telegram đang đòi xác nhận bằng email. Anh đăng nhập một lần ở app Telegram chính thức rồi quay lại đây.")
        case "authorizationStateWaitRegistration":
            stage = .stuck("Số này chưa có tài khoản Telegram. Anh tạo tài khoản bằng app Telegram chính thức trước.")
        case "authorizationStateWaitPremiumPurchase", "authorizationStateWaitOtherDeviceConfirmation":
            stage = .stuck("Telegram đòi thêm một bước mà app chưa làm được. Anh đăng nhập ở app Telegram chính thức trước.")
        case "authorizationStateReady":
            stage = .ready
            Task { await began() }
        case "authorizationStateClosed":
            guard !closes else { return }
            clear()
            isOpen = false
            open()
        default: break
        }
    }

    private func began() async {
        if let me = try? await link.ask(["@type": "getMe"]).map {
            name = (me.text("first_name") + " " + me.text("last_name")).trimmingCharacters(in: .whitespaces)
            myId = me.number("id")
        }
        await loadChats()
        TelegramOutbox.tidy()
        // Phim đã xem nằm lại trong máy: giữ tối đa khoảng 2 GB, cũ nhất đi trước.
        clean(keeping: 2_000_000_000)
    }

    func loadChats() async { _ = try? await link.ask(["@type": "loadChats", "chat_list": ["@type": "chatListMain"], "limit": 100]) }

    // MARK: - Chat

    private func add(_ map: JSONMap) {
        let type = map.object("type") ?? [:]
        let isSuper = type.text("@type") == "chatTypeSupergroup"
        let kind: TelegramChat.Kind = isSuper && type.flag("is_channel") ? .channel : isSuper || type.text("@type") == "chatTypeBasicGroup" ? .group : .person
        let id = map.number("id")
        var chat = TelegramChat(id: id, title: map.text("title"), kind: kind, supergroup: type.number("supergroup_id"))
        chat.unread = Int(map.number("unread_count"))
        chat.readOutbox = map.number("last_read_outbox_message_id")
        chat.user = type.number("user_id")
        chat.allowsText = kind == .person || map.object("permissions")?.flag("can_send_basic_messages") ?? true
        all[id] = chat
        photo(map.object("photo"), of: id)
        last(map.object("last_message"), of: id)
        for position in map.list("positions") { place(position, of: id) }
    }

    private func photo(_ map: JSONMap?, of id: Int64) {
        all[id]?.photo = TelegramFile(map?.object("small"))?.id ?? 0
        all[id]?.mini = map?.object("minithumbnail").flatMap { Data(base64Encoded: $0.text("data")) }
    }

    private func place(_ position: JSONMap, of id: Int64) {
        guard position.object("list")?.text("@type") == "chatListMain" else { return }
        all[id]?.order = position.number("order")
        all[id]?.isPinned = position.flag("is_pinned")
    }

    private func last(_ message: JSONMap?, of id: Int64) {
        guard let message else { return }
        all[id]?.date = Double(message.number("date"))
        let content = message.object("content") ?? [:]
        let text = (content.object("caption") ?? content.object("text"))?.text("text") ?? ""
        let what: String
        switch content.text("@type") {
        case "messageVideo", "messageAnimation": what = "Video"
        case "messagePhoto": what = "Ảnh"
        case "messageDocument": what = "File"
        case "messageAudio": what = "Nhạc"
        case "messageSticker": what = "Sticker"
        case "messageVoiceNote": what = "Tin nhắn thoại"
        default: what = ""
        }
        all[id]?.preview = [what, String(text.prefix(120)).replacingOccurrences(of: "\n", with: " ")].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    func chat(_ id: Int64) -> TelegramChat? { all[id] }

    /// Chat với chính mình.
    func isSaved(_ chat: TelegramChat) -> Bool { myId != 0 && chat.user == myId }

    func title(_ chat: TelegramChat) -> String { isSaved(chat) ? "Tin nhắn đã lưu" : chat.title }

    #if DEBUG
    /// Tên giả cho chat mẫu.
    func pretend(_ names: [Int64: String]) { users = names }
    #endif

    /// Tên người hoặc chat gửi tin.
    func sender(_ id: Int64, isChat: Bool) -> String { (isChat ? all[id]?.title : users[id]) ?? "" }

    /// Anh có được nhắn vào chat này không. Đoán sai thì lúc gửi Telegram báo lỗi.
    func canWrite(_ chat: TelegramChat) -> Bool {
        guard chat.supergroup != 0 else { return chat.allowsText }
        guard let mine = rights[chat.supergroup] else { return chat.kind != .channel }
        switch mine.status {
        case "chatMemberStatusCreator": return true
        case "chatMemberStatusAdministrator": return !mine.isChannel || mine.posts
        case "chatMemberStatusMember": return !mine.isChannel && chat.allowsText
        case "chatMemberStatusRestricted": return !mine.isChannel && chat.allowsText && mine.restrictedText
        default: return false
        }
    }

    /// Chat "Tin nhắn đã lưu"; chưa có trong danh sách thì nhờ Telegram mở.
    func savedChat() async throws -> TelegramChat {
        if let had = all.values.first(where: { isSaved($0) }) { return had }
        guard myId != 0 else { throw NasError("Telegram chưa sẵn sàng, anh đợi một chút.") }
        let map = try await link.ask(["@type": "createPrivateChat", "user_id": myId, "force": false]).map
        if all[map.number("id")] == nil { add(map) }
        guard let chat = all[map.number("id")] else { throw NasError("Không mở được Tin nhắn đã lưu.") }
        return chat
    }

    /// Màn chat bắt đầu và thôi nghe tin mới.
    func follow(_ talk: TelegramTalk) {
        talks = talks.filter { $0.value.talk != nil }
        talks[ObjectIdentifier(talk)] = Weak(talk: talk)
    }

    func unfollow(_ talk: TelegramTalk) { talks[ObjectIdentifier(talk)] = nil }

    /// Bấm link t.me: mở đúng chat và tin, nếu Telegram biết link đó.
    func place(of address: String) async -> TelegramPlace? {
        if let info = try? await link.ask(["@type": "getMessageLinkInfo", "url": address], seconds: 15).map, info.number("chat_id") != 0 {
            let chat = info.number("chat_id"), message = info.object("message")?.number("id") ?? 0
            return TelegramPlace(chat: chat, title: all[chat]?.title ?? "", message: message, whole: true)
        }
        guard let url = URL(string: address), let name = url.pathComponents.dropFirst().first, name.contains(#/^[A-Za-z][A-Za-z0-9_]{3,31}$/#),
              !["joinchat", "addstickers", "proxy", "socks", "share", "addlist"].contains(name.lowercased()),
              let map = try? await link.ask(["@type": "searchPublicChat", "username": name], seconds: 15).map else { return nil }
        if all[map.number("id")] == nil { add(map) }
        return TelegramPlace(chat: map.number("id"), title: map.text("title"))
    }

    func markRead(_ chat: TelegramChat) async {
        guard let map = try? await link.ask(["@type": "getChatHistory", "chat_id": chat.id, "from_message_id": 0, "offset": 0, "limit": 1, "only_local": false]).map,
              let last = map.list("messages").first?.number("id") else { return }
        link.tell(["@type": "viewMessages", "chat_id": chat.id, "message_ids": [last], "force_read": true])
    }

    // MARK: - Chủ đề trong nhóm

    struct Topic: Identifiable, Hashable {
        let id: Int64
        let name: String
        var unread = 0
        var preview = ""
        var date: Double = 0
        var isPinned = false
        var isClosed = false
    }

    func isForum(_ chat: TelegramChat) -> Bool { chat.supergroup != 0 && forums.contains(chat.supergroup) }

    func topics(of chat: Int64) async throws -> [Topic] {
        let reply = try await link.ask(["@type": "getForumTopics", "chat_id": chat, "query": "", "offset_date": 0, "offset_message_id": 0,
                                        "offset_forum_topic_id": 0, "limit": 100])
        return reply.map.list("topics").compactMap { map in
            guard let info = map.object("info") else { return nil }
            let last = map.object("last_message").flatMap { TelegramMessage($0) }
            return Topic(id: info.number("forum_topic_id"), name: info.text("name").isEmpty ? "Chung" : info.text("name"),
                         unread: Int(map.number("unread_count")), preview: last?.line ?? "", date: last?.date ?? 0,
                         isPinned: map.flag("is_pinned"), isClosed: info.flag("is_closed"))
        }
    }

    // MARK: - Tìm phim, file, ảnh

    enum Filter: String, CaseIterable, Identifiable {
        case video = "Phim"
        case file = "File"
        case photo = "Ảnh"

        var id: String { rawValue }
        fileprivate var type: String {
            switch self {
            case .video: return "searchMessagesFilterVideo"
            case .file: return "searchMessagesFilterDocument"
            case .photo: return "searchMessagesFilterPhoto"
            }
        }
    }

    /// `chat` trống là tìm trong mọi chat. `next` trống là hết.
    func find(_ query: String, chat: Int64?, topic: Int64?, filter: Filter, after: String) async throws -> (items: [TelegramMedia], next: String) {
        if let chat {
            var request: JSONMap = ["@type": "searchChatMessages", "chat_id": chat, "query": query, "from_message_id": Int64(after) ?? 0,
                                    "offset": 0, "limit": 50, "filter": ["@type": filter.type]]
            if let topic { request["topic_id"] = ["@type": "messageTopicForum", "forum_topic_id": topic] as JSONMap }
            let map = try await link.ask(request).map
            let next = map.number("next_from_message_id")
            return (map.list("messages").compactMap { TelegramMedia($0) }, next == 0 ? "" : "\(next)")
        }
        let map = try await link.ask(["@type": "searchMessages", "query": query, "offset": after, "limit": 50, "filter": ["@type": filter.type],
                                      "min_date": 0, "max_date": 0]).map
        return (map.list("messages").compactMap { TelegramMedia($0) }, map.text("next_offset"))
    }

    // MARK: - Phim

    /// Mã file của TDLib đổi theo phiên, nên phim được nhớ bằng chat và tin nhắn.
    func media(_ id: String) async throws -> TelegramMedia {
        let parts = id.split(separator: ":").compactMap { Int64($0) }
        guard parts.count == 2 else { throw NasError("Phim Telegram không hợp lệ.") }
        try await waitReady()
        try await link.ask(["@type": "getChat", "chat_id": parts[0]])
        let map = try await link.ask(["@type": "getMessage", "chat_id": parts[0], "message_id": parts[1]]).map
        guard let found = TelegramMedia(map) else { throw NasError("Tin này không còn phim.") }
        return found
    }

    func playLink(_ id: String, quiet: Bool = false) async throws -> PlayLink {
        let media = try await media(id)
        guard let file = link.file(media.file) else { throw NasError("Telegram không cho biết file.") }
        if file.isDone, FileManager.default.fileExists(atPath: file.path) { return PlayLink(url: URL(filePath: file.path)) }
        // Xem tới đâu máy giữ tới đó: gần hết chỗ thì dọn phim đã xem trước, vẫn chật thì báo ngay thay vì đứng giữa phim.
        if !quiet, let free = FileDownload.freeSpace(), free < min(file.size - file.downloaded, 1_500_000_000) + 300_000_000 {
            if await !TelegramFiles.shared.isSaving {
                _ = try? await link.ask(["@type": "optimizeStorage", "size": 0, "ttl": 0, "count": 0, "immunity_delay": 0, "file_types": [] as [Any],
                                         "chat_ids": [] as [Any], "exclude_chat_ids": [] as [Any], "return_deleted_file_statistics": false, "chat_limit": 0], seconds: 30)
            }
            if let now = FileDownload.freeSpace(), now < 500_000_000 { throw NasError("iPhone chỉ còn trống \(PikPakFile.sizeText(now)), chưa đủ để xem phim này.") }
        }
        return PlayLink(url: try await TelegramFiles.shared.address(file, name: media.name, quiet: quiet))
    }

    /// Tải trọn rồi trả về một bản chép; bản của TDLib được dọn để khỏi tốn chỗ hai lần.
    func save(_ id: String, to folder: URL, meter: DownloadMeter) async throws -> URL {
        let media = try await media(id)
        guard media.canSave else { throw DownloadRefused("Kênh này không cho lưu nội dung.") }
        let got = try await TelegramFiles.shared.whole(media.file, meter: meter)
        let target = folder.appending(path: "telegram")
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.copyItem(at: got, to: target)
        link.tell(["@type": "deleteFile", "file_id": media.file])
        return target
    }

    func read(_ id: String) async throws -> Data {
        try Data(contentsOf: try await TelegramFiles.shared.whole(try await media(id).file, priority: 30))
    }

    /// Ảnh nhỏ của chat và phim.
    func picture(_ file: Int32) async -> UIImage? {
        guard file != 0 else { return nil }
        if let had = pictures.object(forKey: NSNumber(value: file)) { return had }
        guard let url = try? await TelegramFiles.shared.whole(file, priority: 2),
              let image = await UIImage(contentsOfFile: url.path)?.byPreparingForDisplay() else { return nil }
        pictures.setObject(image, forKey: NSNumber(value: file))
        return image
    }

    // MARK: - Dung lượng và proxy

    func storage() async -> Int64 { (try? await link.ask(["@type": "getStorageStatisticsFast"]).map.number("files_size")) ?? 0 }

    func clean(keeping bytes: Int64) {
        let rest = bytes == 0 ? 0 : -1
        link.tell(["@type": "optimizeStorage", "size": bytes, "ttl": rest, "count": rest, "immunity_delay": rest, "file_types": [] as [Any],
                   "chat_ids": [] as [Any], "exclude_chat_ids": [] as [Any], "return_deleted_file_statistics": false, "chat_limit": 0])
    }

    /// Nhận link proxy của Telegram: t.me/proxy?..., t.me/socks?..., tg://proxy?...
    func useProxy(_ text: String) async throws {
        let parts = URLComponents(string: text.trimmingCharacters(in: .whitespaces))
        func value(_ key: String) -> String { parts?.queryItems?.first { $0.name == key }?.value ?? "" }
        guard !value("server").isEmpty, let port = Int(value("port")), port > 0 else {
            throw NasError("Link proxy phải có dạng t.me/proxy?server=…&port=…&secret=…")
        }
        let type: JSONMap = value("secret").isEmpty
            ? ["@type": "proxyTypeSocks5", "username": value("user"), "password": value("pass")]
            : ["@type": "proxyTypeMtproto", "secret": value("secret")]
        open()
        let new: JSONMap = ["@type": "proxy", "server": value("server"), "port": port, "type": type]
        let old = (try? await link.ask(["@type": "getProxies"]).map.list("proxies")) ?? []
        // Đang có proxy thì thử cái mới trước, không vào được thì vẫn dùng cái cũ.
        if old.contains(where: { $0.flag("is_enabled") }) {
            do { try await link.ask(["@type": "pingProxy", "proxy": new], seconds: 20) } catch {
                try Task.checkCancellation()
                throw NasError("Proxy mới chưa vào được nên app vẫn dùng proxy cũ. " + (errorText(error) ?? ""))
            }
        }
        let id = try await link.ask(["@type": "addProxy", "proxy": new, "enable": true, "comment": ""]).map.number("id")
        for proxy in old where proxy.number("id") != id { _ = try? await link.ask(["@type": "removeProxy", "proxy_id": proxy.number("id")]) }
        hasProxy = true
        UserDefaults.standard.set(true, forKey: "telegram.proxy")
    }

    func dropProxies() async {
        for proxy in (try? await link.ask(["@type": "getProxies"]).map.list("proxies")) ?? [] {
            _ = try? await link.ask(["@type": "removeProxy", "proxy_id": proxy.number("id")])
        }
        hasProxy = false
        UserDefaults.standard.set(false, forKey: "telegram.proxy")
    }
}
