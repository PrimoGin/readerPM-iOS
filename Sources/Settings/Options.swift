import Foundation

/// Các lựa chọn nhỏ trong Cài đặt. Màn hình đọc, ghi bằng `@AppStorage` cùng khoá; phần chạy đọc ở đây.
enum Options {
    static let duck = "web.duck", asksWeb = "dl.askWeb", connections = "dl.connections", parallel = "dl.parallel"
    static let shrinks = "web.shrinks"
    static let buffer = "player.buffer", webAhead = "ai.webAhead", groqModel = "groq.model"
    static let pikPakOriginal = "ai.pikpakGoc"
    static let looksUp = "movies.lookUp", translatesMovies = "movies.translate", javBus = "movies.javbus"

    private static var store: UserDefaults { .standard }

    private static func on(_ key: String, _ ready: Bool = true) -> Bool { store.object(forKey: key) as? Bool ?? ready }

    /// Tìm bằng DuckDuckGo thay cho Google.
    static var searchesDuck: Bool { on(duck, false) }
    /// Cuộn trang xuống thì thanh địa chỉ thu nhỏ.
    static var shrinksBar: Bool { on(shrinks) }
    /// Trang đưa file thì hỏi trước khi tải.
    static var asksBeforeWebDownload: Bool { on(asksWeb) }
    /// Nghe trước phim web tối đa 20 phút; tắt thì chỉ nghe sát chỗ đang xem.
    static var hearsWebAhead: Bool { on(webAhead) }

    /// Gửi PikPak tiếng của bản gốc thay cho bản nhỏ đổi sẵn: để so lời dịch với app PikPak, tốn mạng hơn.
    static var sendsOriginal: Bool { on(pikPakOriginal, false) }

    /// Tra thông tin phim theo mã trong tên file.
    static var looksUpMovies: Bool { on(looksUp) }
    /// Dịch tên và nội dung phim tra được sang tiếng Việt.
    static var translatesMovieInfo: Bool { on(translatesMovies) }

    static let javBusReady = "www.javbus.com"
    /// Trang JavBus hay đổi tên miền; để trống hoặc gõ sai thì dùng tên miền gốc.
    static var javBusHost: String { host(store.string(forKey: javBus) ?? "") ?? javBusReady }

    /// Tên máy chủ trong chữ anh gõ hoặc dán, bỏ https:// và đường dẫn. `nil` là không phải tên miền.
    static func host(_ text: String) -> String? {
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let host = URL(string: typed.contains("://") ? typed : "https://" + typed)?.host ?? ""
        return host.wholeMatch(of: #/([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z][a-z0-9-]+/#) == nil ? nil : host
    }

    static let connectionChoices = [1, 2, 4, 6, 8]
    /// Số luồng cho mỗi file.
    static var fileConnections: Int {
        let n = store.integer(forKey: connections)
        return connectionChoices.contains(n) ? n : 6
    }

    static let parallelChoices = [1, 2, 3, 4]
    /// Số file tải cùng lúc.
    static var filesAtOnce: Int {
        let n = store.integer(forKey: parallel)
        return parallelChoices.contains(n) ? n : 2
    }

    /// Mili giây VLC đọc sẵn trước khi phát, cùng ba mức với readerPM.
    static let buffers = [3_000, 20_000, 60_000]
    static var bufferTime: Int { buffers[min(max(store.integer(forKey: buffer), 0), buffers.count - 1)] }
}
