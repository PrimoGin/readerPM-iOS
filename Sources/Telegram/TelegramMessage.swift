import Foundation
import SwiftUI

/// Một tin trong chat, đã chuyển thành thứ để vẽ.
struct TelegramMessage: Identifiable, Equatable {
    enum Delivery: Equatable {
        case sent, sending
        case failed(String)
    }

    let id: Int64
    let chatId: Int64
    /// Người gửi, hoặc chat gửi (kênh, quản trị viên ẩn danh).
    let senderId: Int64
    let isFromChat: Bool
    let isMine: Bool
    let isPost: Bool
    let date: Double
    /// Tên trong chữ ký của bài đăng kênh.
    let signature: String
    let topicId: Int64
    let replyTo: Int64
    /// Đoạn được trích khi trả lời.
    let replyQuote: String
    let forwardedFrom: Source?
    let canSave: Bool
    var isEdited: Bool
    var delivery: Delivery
    var body: Body

    enum Source: Equatable {
        case user(Int64), chat(Int64), name(String)
    }

    /// Phần nội dung, đổi được khi tin bị sửa.
    struct Body: Equatable {
        var media: TelegramMedia?
        /// Rộng chia cao, để dành chỗ trước khi ảnh về.
        var shape: Double = 16.0 / 9
        var text = AttributedString()
        var plain = ""
        /// Tin của hệ thống ("đã vào nhóm"), vẽ ở giữa, không có bong bóng.
        var isNotice = false
        /// Sticker: hình tĩnh, hoặc biểu tượng cảm xúc thay cho nó.
        var sticker: Int32 = 0
    }

    init?(_ map: JSONMap) {
        guard map.number("id") != 0, let content = map.object("content") else { return nil }
        id = map.number("id")
        chatId = map.number("chat_id")
        let sender = map.object("sender_id") ?? [:]
        isFromChat = sender.text("@type") == "messageSenderChat"
        senderId = sender.number(isFromChat ? "chat_id" : "user_id")
        isMine = map.flag("is_outgoing")
        isPost = map.flag("is_channel_post")
        date = Double(map.number("date"))
        signature = map.text("author_signature")
        topicId = map.object("topic_id")?.number("forum_topic_id") ?? 0
        let reply = map.object("reply_to")
        let isReply = reply?.text("@type") == "messageReplyToMessage"
        replyTo = isReply && [0, chatId].contains(reply?.number("chat_id") ?? 0) ? reply?.number("message_id") ?? 0 : 0
        replyQuote = reply?.object("quote")?.object("text")?.text("text") ?? ""
        if let origin = map.object("forward_info")?.object("origin") {
            switch origin.text("@type") {
            case "messageOriginUser": forwardedFrom = .user(origin.number("sender_user_id"))
            case "messageOriginChat": forwardedFrom = .chat(origin.number("sender_chat_id"))
            case "messageOriginChannel": forwardedFrom = .chat(origin.number("chat_id"))
            default: forwardedFrom = .name(origin.text("sender_name"))
            }
        } else { forwardedFrom = nil }
        canSave = map["can_be_saved"] == nil || map.flag("can_be_saved")
        isEdited = map.number("edit_date") > 0
        let state = map.object("sending_state")
        switch state?.text("@type") ?? "" {
        case "messageSendingStatePending": delivery = .sending
        case "messageSendingStateFailed":
            let error = state?.object("error") ?? [:]
            delivery = .failed(TelegramError(code: error.number("code"), raw: error.text("message")).errorDescription ?? "")
        default: delivery = .sent
        }
        body = Body(content, media: TelegramMedia(map))
    }

    /// Một dòng ngắn: dùng cho tin được trả lời, kết quả tìm, danh sách chat.
    var line: String { body.line }

    /// Magnet và ed2k trong tin, Telegram không tự nhận ra hai loại này.
    var torrents: [String] { TelegramText.torrents(in: body.plain).map(\.link) }
}

extension TelegramMessage.Body {
    init(_ content: JSONMap, media: TelegramMedia?) {
        self.media = media
        let type = content.text("@type")
        if let words = content.object("caption") ?? content.object("text"), type != "messageGame" { set(words) }
        func size(_ map: JSONMap?) {
            guard let map, map.number("width") > 0, map.number("height") > 0 else { return }
            shape = min(2.4, max(0.56, Double(map.number("width")) / Double(map.number("height"))))
        }
        switch type {
        case "messageText": break
        case "messageVideo": size(content.object("video"))
        case "messageAnimation": size(content.object("animation"))
        case "messagePhoto": size(content.object("photo")?.list("sizes").last)
        case "messageVideoNote": shape = 1
        case "messageDocument", "messageAudio", "messageVoiceNote": break
        case "messageSticker":
            let s = content.object("sticker") ?? [:]
            size(s)
            // Loại .webp vẽ được ngay; loại động thì lấy hình thu nhỏ.
            let isStill = s.object("format")?.text("@type") == "stickerFormatWebp"
            sticker = TelegramFile(isStill ? s.object("sticker") : s.object("thumbnail")?.object("file"))?.id ?? 0
            plain = s.text("emoji")
            text = AttributedString(plain)
        case "messageAnimatedEmoji": say(content.text("emoji"))
        case "messageDice": say(content.text("emoji") + (content.number("value") > 0 ? " \(content.number("value"))" : ""))
        case "messagePoll":
            let poll = content.object("poll") ?? [:]
            let answers = poll.list("options").map { "• " + ($0.object("text")?.text("text") ?? "") + " (\($0.number("vote_percentage"))%)" }
            say((["Bình chọn: " + (poll.object("question")?.text("text") ?? "")] + answers).joined(separator: "\n"))
        case "messageLocation", "messageVenue":
            let place = content.object("location") ?? content.object("venue")?.object("location") ?? [:]
            let lat = (place["latitude"] as? NSNumber)?.doubleValue ?? 0, long = (place["longitude"] as? NSNumber)?.doubleValue ?? 0
            let name = content.object("venue")?.text("title") ?? ""
            say("Vị trí" + (name.isEmpty ? "" : ": " + name))
            text.link = URL(string: "https://maps.apple.com/?ll=\(lat),\(long)")
        case "messageContact":
            let c = content.object("contact") ?? [:]
            say("Danh bạ: " + (c.text("first_name") + " " + c.text("last_name")).trimmingCharacters(in: .whitespaces) + " " + c.text("phone_number"))
        case "messagePaidMedia": if plain.isEmpty { say("Nội dung trả phí") }
        case "messageStory": say("Tin 24 giờ, xem trong app Telegram")
        case "messageCall": notice("Cuộc gọi")
        case "messageChatAddMembers", "messageChatJoinByLink", "messageChatJoinByRequest": notice("đã vào nhóm")
        case "messageChatDeleteMember": notice("đã rời nhóm")
        case "messageChatChangeTitle": notice("Đổi tên thành “\(content.text("title"))”")
        case "messageChatChangePhoto": notice("Đổi ảnh đại diện")
        case "messagePinMessage": notice("đã ghim một tin")
        case "messageForumTopicCreated": notice("Tạo chủ đề “\(content.text("name"))”")
        case "messageForumTopicEdited", "messageForumTopicIsClosedToggled": notice("Sửa chủ đề")
        case "messageContactRegistered": notice("đã dùng Telegram")
        case "messageChatUpgradeTo", "messageChatUpgradeFrom", "messageSupergroupChatCreate", "messageBasicGroupChatCreate": notice("Đã tạo nhóm")
        default: if plain.isEmpty { notice("Loại tin này app chưa hiện được") }
        }
    }

    private mutating func set(_ words: JSONMap) {
        plain = words.text("text")
        text = TelegramText.styled(plain, words.list("entities"))
    }

    private mutating func say(_ words: String) {
        plain = words
        text = AttributedString(words)
    }

    private mutating func notice(_ words: String) {
        say(words)
        isNotice = true
    }

    var line: String {
        let words = plain.split(whereSeparator: \.isNewline).joined(separator: " ").prefix(140)
        if sticker != 0 { return "Sticker " + words }
        guard let media else { return String(words) }
        switch media.kind {
        case .photo: return words.isEmpty ? "Ảnh" : "Ảnh · " + words
        case .video: return "Video · " + (words.isEmpty ? media.name : String(words))
        case .file: return (media.isSound ? "Nhạc · " : "File · ") + media.name
        }
    }
}

/// Chữ trong tin: đậm, nghiêng, link; thêm magnet và ed2k.
enum TelegramText {
    static func styled(_ plain: String, _ entities: [JSONMap]) -> AttributedString {
        var out = AttributedString(plain)
        /// Telegram đếm theo UTF-16.
        func span(_ from: Int, _ count: Int) -> (text: Substring, range: Range<AttributedString.Index>)? {
            let units = plain.utf16
            guard from >= 0, count > 0, let a = units.index(units.startIndex, offsetBy: from, limitedBy: units.endIndex),
                  let b = units.index(a, offsetBy: count, limitedBy: units.endIndex),
                  let start = AttributedString.Index(a, within: out), let end = AttributedString.Index(b, within: out), start < end else { return nil }
            return (plain[a..<b], start..<end)
        }
        func link(_ range: Range<AttributedString.Index>, _ address: String) {
            guard let url = url(address) else { return }
            out[range].link = url
            out[range].underlineStyle = .single
        }
        func style(_ range: Range<AttributedString.Index>, _ new: InlinePresentationIntent) {
            var all = out[range].inlinePresentationIntent ?? []
            all.insert(new)
            out[range].inlinePresentationIntent = all
        }
        for entity in entities {
            guard let (words, range) = span(Int(entity.number("offset")), Int(entity.number("length"))) else { continue }
            let type = entity.object("type") ?? [:]
            switch type.text("@type") {
            case "textEntityTypeBold": style(range, .stronglyEmphasized)
            case "textEntityTypeItalic": style(range, .emphasized)
            case "textEntityTypeCode", "textEntityTypePre", "textEntityTypePreCode": style(range, .code)
            case "textEntityTypeStrikethrough": out[range].strikethroughStyle = .single
            case "textEntityTypeUnderline": out[range].underlineStyle = .single
            case "textEntityTypeUrl": link(range, String(words))
            case "textEntityTypeTextUrl": link(range, type.text("url"))
            case "textEntityTypeMention": link(range, "https://t.me/" + words.dropFirst())
            case "textEntityTypeEmailAddress": link(range, "mailto:" + words)
            case "textEntityTypePhoneNumber": link(range, "tel:" + words.filter { $0.isNumber || $0 == "+" })
            default: break
            }
        }
        for found in torrents(in: plain) {
            if let start = AttributedString.Index(found.range.lowerBound, within: out), let end = AttributedString.Index(found.range.upperBound, within: out) {
                link(start..<end, found.link)
            }
        }
        return out
    }

    static func torrents(in text: String) -> [(link: String, range: Range<String.Index>)] {
        text.matches(of: #/(?:magnet:\?|ed2k:\/\/)\S+/#.ignoresCase()).map { (String($0.output), $0.range) }
    }

    /// Địa chỉ gõ thiếu https:// thì thêm vào; ed2k có dấu | phải mã hoá mới thành địa chỉ hợp lệ.
    static func url(_ address: String) -> URL? {
        var full = address.trimmingCharacters(in: .whitespaces)
        if !full.contains(#/^[A-Za-z][A-Za-z0-9+.-]*:/#) || full.contains(#/^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+:\d+/#) { full = "https://" + full }
        if full.lowercased().hasPrefix("ed2k:") { full = full.replacingOccurrences(of: "|", with: "%7C") }
        return URL(string: full)
    }

    /// Một link bấm trong tin nên mở ở đâu.
    enum Door: Equatable {
        /// Link chia sẻ PikPak, magnet, ed2k.
        case pikpak(String)
        /// Trang web: tab Trình duyệt.
        case page(URL)
        /// Chat hoặc tin trong Telegram.
        case telegram(String)
        /// mailto, tel...: app khác lo.
        case system
    }

    static func door(_ url: URL) -> Door {
        let text = url.absoluteString, low = text.lowercased()
        if low.hasPrefix("magnet:") { return .pikpak(text) }
        if low.hasPrefix("ed2k:") { return .pikpak(text.replacingOccurrences(of: "%7C", with: "|", options: .caseInsensitive)) }
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return low.hasPrefix("tg:") ? .telegram(text) : .system }
        if !PastedLinks(text).shares.isEmpty { return .pikpak(text) }
        if ["t.me", "telegram.me", "telegram.dog"].contains(url.host?.lowercased() ?? "") { return .telegram(text) }
        return .page(url)
    }
}
