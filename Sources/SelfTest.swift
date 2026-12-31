#if DEBUG
import AVFoundation
import CryptoKit
import MediaPlayer
import Network
import SwiftUI
import UniformTypeIdentifiers
import VLCKitSPM
import WebKit

/// Bài tự thử trên iPhone giả lập (.github/workflows/thu.yml), không có trong bản cài. Kết quả ghi vào Documents/selftest.txt.
struct SelfTestView: View {
    @State private var log = ""

    var body: some View {
        ScrollView { Text(log).font(.footnote.monospaced()).frame(maxWidth: .infinity, alignment: .leading) }
            .task { await SelfTest { log += $0 + "\n" }.run() }
    }
}

/// Các hàng mới của bảng Phụ đề và bảng tên riêng, để chụp hình.
struct SubtitleTryout: View {
    let names: Bool
    @State var model: SubtitleModel

    var body: some View {
        if names {
            NameListSheet(subtitles: model)
        } else {
            VStack(alignment: .leading, spacing: 20) {
                SubtitleOffsetRow(subtitles: model)
                SubtitleStyleRows(isInside: true)
                Spacer()
            }
            .frame(width: 258)
            .padding(.top, 30)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .background(Palette.surface.ignoresSafeArea())
            .onAppear {
                model.offset = -1500
                SubtitleStyle.shared.size = 1.4
            }
            .onDisappear { SubtitleStyle.shared.reset() }
        }
    }
}

/// Máy giả ở research/may-gia.
enum SelfTestData {
    static let ftp: NasServer = {
        var s = NasServer(id: "thu-ftp", name: "NAS thử", kind: .ftp, lan: "127.0.0.1", port: 2121, user: "son", password: "mat khau&1")
        s.qbPort = 18080
        s.qbUser = "admin"
        s.qbPassword = "a&b=c+d"
        return s
    }()
    static let dav = NasServer(id: "thu-dav", name: "NAS thử", kind: .webdav, lan: "127.0.0.1", port: 8081, user: "son", password: "mat khau&1")

    /// Vài mục trong link chia sẻ PikPak, đúng dạng máy chủ trả về.
    static var shared: [LibraryEntry] {
        let files: [JSONMap] = [
            ["id": "a", "name": "Mùa 1", "kind": "drive#folder", "parent_id": "goc"],
            ["id": "b", "name": "Tập 1.mkv", "kind": "drive#file", "size": "2254857830", "file_category": "VIDEO", "params": ["duration": "2710"] as JSONMap],
            ["id": "c", "name": "Tập 1.srt", "kind": "drive#file", "size": "81920"],
        ]
        return files.map { LibraryEntry(PikPakFile(json: $0), share: "VOabc123", parent: "") }
    }

    /// Chat mẫu, đúng dạng TDLib trả về: chữ có link, trả lời, ảnh, phim, file, tin hệ thống, tin gửi hỏng.
    @MainActor static var chat: [JSONMap] {
        TelegramModel.shared.pretend([10: "Minh Trần", 11: "Lan", 12: "Hải Đăng"])
        func mini(_ a: UIColor, _ b: UIColor) -> String {
            let size = CGSize(width: 40, height: 26)
            return UIGraphicsImageRenderer(size: size).jpegData(withCompressionQuality: 0.7) { c in
                a.setFill(); c.fill(CGRect(origin: .zero, size: size))
                b.setFill(); c.cgContext.fillEllipse(in: CGRect(x: 8, y: 6, width: 26, height: 26))
            }.base64EncodedString()
        }
        func file(_ id: Int, _ size: Int) -> JSONMap { ["@type": "file", "id": id, "size": size, "local": ["path": ""] as JSONMap] }
        func words(_ text: String, _ marks: [(String, JSONMap)] = []) -> JSONMap {
            ["@type": "formattedText", "text": text, "entities": marks.map { part, type -> JSONMap in
                let range = (text as NSString).range(of: part)
                return ["offset": range.location, "length": range.length, "type": type]
            }]
        }
        let now = Int(Date().timeIntervalSince1970)
        var id = 0
        func message(_ user: Int, _ ago: Int, _ content: JSONMap, _ more: JSONMap = [:]) -> JSONMap {
            id += 1
            var out: JSONMap = ["@type": "message", "id": id << 20, "chat_id": 1, "date": now - ago, "is_outgoing": user == 0, "can_be_saved": true,
                                "sender_id": ["@type": "messageSenderUser", "user_id": user] as JSONMap, "content": content]
            out.merge(more) { $1 }
            return out
        }
        func text(_ user: Int, _ ago: Int, _ body: JSONMap, _ more: JSONMap = [:]) -> JSONMap { message(user, ago, ["@type": "messageText", "text": body], more) }
        var all = (1...60).map { text([10, 11, 12, 0][$0 % 4], 200_000 - $0 * 600, words("Tin cũ số \($0)")) }
        all += [
            message(11, 90_000, ["@type": "messageChatJoinByLink"]),
            text(10, 9_000, words("Phim 🎬 mới đây: mypikpak.com/s/VOabc123 xem thử, bản đẹp", [
                ("mypikpak.com/s/VOabc123", ["@type": "textEntityTypeUrl"]), ("bản đẹp", ["@type": "textEntityTypeBold"])])),
            message(10, 8_900, ["@type": "messageVideo", "caption": words("Tập 2 có phụ đề"), "video": [
                "duration": 2710, "width": 1920, "height": 1080, "file_name": "tap2.mp4", "mime_type": "video/mp4", "video": file(21, 734_003_200),
                "minithumbnail": ["data": mini(.systemIndigo, .systemOrange)] as JSONMap] as JSONMap]),
            message(11, 5_000, ["@type": "messageDocument", "caption": words(""), "document": [
                "file_name": "Truyện dài tập 1-200.epub", "mime_type": "application/epub+zip", "document": file(22, 3_145_728)] as JSONMap]),
            text(0, 4_000, words("Cảm ơn em, để anh xem"), ["reply_to": ["@type": "messageReplyToMessage", "chat_id": 1, "message_id": 63 << 20] as JSONMap]),
            text(0, 3_900, words("Có bản 4K không em"), ["sending_state": ["@type": "messageSendingStateFailed", "error": ["code": 400, "message": "CHAT_WRITE_FORBIDDEN"] as JSONMap] as JSONMap]),
            text(11, 3_000, words("Phim này nè"), ["reply_to": ["@type": "messageReplyToMessage", "chat_id": 1, "message_id": 20 << 20] as JSONMap]),
            text(12, 600, words("magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567 đây anh")),
            text(12, 60, words("Tối nay xem tập 3 nhé anh em")),
        ]
        return all
    }
}

@MainActor
private final class SelfTest {
    private let show: (String) -> Void
    private var text = ""
    private var servers: [LocalServer] = []

    init(_ show: @escaping (String) -> Void) { self.show = show }

    private struct Wrong: LocalizedError {
        let text: String
        var errorDescription: String? { text }
    }

    private func write(_ line: String) {
        text += line + "\n"
        if !line.hasPrefix("ANH ") { show(line) }
        try? text.write(to: URL.documentsDirectory.appending(path: "selftest.txt"), atomically: true, encoding: .utf8)
    }

    private func test(_ name: String, seconds: Double = 60, _ work: @escaping @MainActor () async throws -> String) async {
        // `-only "nghe tiếng|mô hình"`: chỉ chạy các bài có một trong các chữ này.
        if let only = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)["only"].map({ "\($0)" }), !only.isEmpty,
           !only.split(separator: "|").contains(where: { name.localizedCaseInsensitiveContains(String($0)) }) { return }
        let start = Date()
        write("... " + name)
        let answer: String
        do {
            let note = try await withThrowingTaskGroup(of: String.self) { group in
                group.addTask { try await work() }
                group.addTask {
                    try await Task.sleep(for: .seconds(seconds))
                    throw Wrong(text: "quá \(Int(seconds)) giây")
                }
                defer { group.cancelAll() }
                return try await group.next() ?? ""
            }
            answer = "ĐẠT  \(name): \(note)"
        } catch {
            answer = "HỎNG \(name): \((error as? LocalizedError)?.errorDescription ?? "\(error)")"
        }
        write(answer + String(format: " (%.1f giây)", Date().timeIntervalSince(start)))
    }

    private func get(_ address: String) async throws -> (Data, Int) {
        guard let url = URL(string: address) else { throw Wrong(text: "link hỏng") }
        let (data, response) = try await WebTunnel.shared.session().data(for: URLRequest(url: url, timeoutInterval: 20))
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    private func through(_ setting: WebTunnel.Setting, _ address: String) async throws -> String {
        WebTunnel.shared.change(setting)
        await WebTunnel.shared.apply()
        let before = WebTunnel.shared.served
        let (data, status) = try await get(address)
        guard status == 200, !data.isEmpty else { throw Wrong(text: "mã \(status)") }
        guard WebTunnel.shared.served > before else { throw Wrong(text: "không đi qua proxy") }
        return "\(data.count) byte"
    }

    private static let samples = "https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_4x3/gear1/"

    func run() async {
        write("bắt đầu")
        let old = WebTunnel.shared.setting
        for cut in ClientHello.Cut.allCases {
            await test("tách gói \(cut.rawValue)") {
                try await self.through(.init(cuts: true, cut: cut, rescues: false), "https://www.cloudflare.com/cdn-cgi/trace")
            }
        }
        for dns in SecureDNS.all {
            await test("DNS \(dns.id)", seconds: 40) {
                try await self.through(.init(cuts: true, dns: dns.id, rescues: false), "https://example.com/")
            }
        }
        await test("DNS đã chọn thật sự được dùng") {
            let page = "https://doubleclick.net/"
            _ = try await self.through(.init(cuts: true, dns: "cloudflare", rescues: false), "https://www.google.com/robots.txt")
            WebTunnel.shared.change(.init(cuts: true, dns: "adguard", rescues: false))
            let blocked = (try? await self.get(page)) == nil
            WebTunnel.shared.change(.init(cuts: true, dns: "cloudflare", rescues: false))
            let opened = (try? await self.get(page)) != nil
            guard blocked, opened else { throw Wrong(text: "AdGuard chặn: \(blocked), Cloudflare mở: \(opened)") }
            return "AdGuard chặn trang quảng cáo, Cloudflare thì mở"
        }
        await test("tên miền không có thật thì báo lỗi") {
            do {
                _ = try await self.through(.init(), "https://khong-co-that.invalid/")
            } catch let error as URLError { return errorText(error) ?? "mã \(error.code.rawValue)" }
            throw Wrong(text: "vẫn trả lời")
        }
        WebTunnel.shared.change(.init(rescues: false)) // để trình duyệt đi qua cổng
        await test("trình duyệt đi qua proxy") { try await self.browser() }
        await networkTests()
        await directTests()
        await protocolTests()
        await connectionTests()
        await settingsTests()
        await test("bộ lọc quảng cáo", seconds: 240) {
            let blocker = AdBlocker()
            await blocker.prepare()
            guard !blocker.rules.isEmpty else { throw Wrong(text: "không có bộ lọc nào") }
            guard blocker.page.steps > 200, blocker.page.calls > 1500 else { throw Wrong(text: "thiếu luật trong trang: \(blocker.page.steps), \(blocker.page.calls)") }
            let start = Date()
            let again = await PageRules.read([blocker.page.text])
            let read = Date().timeIntervalSince(start)
            let found = again.found("www.google.co.uk", isFrame: true)
            return "\(blocker.rules.count) bộ, \(blocker.count) quy tắc, WebKit từ chối \(blocker.refused), nâng cao \(blocker.page.steps), scriptlet \(blocker.page.calls) (thiếu \(blocker.page.missing)), đọc lại \(String(format: "%.2f", read)) giây, google có \(found.steps.count) + \(found.css.count) chữ; \(blocker.error ?? "tải đủ")"
        }
        await test("chặn quảng cáo: WebKit hiểu mọi quy tắc ẩn", seconds: 200) { try await self.hideRules() }
        await test("chặn quảng cáo: trang mẫu", seconds: 90) { try await self.adPage() }
        await test("chặn quảng cáo: trang cấm style", seconds: 60) { try await self.strictPage() }
        await test("chặn quảng cáo: chọn phần tử để ẩn", seconds: 90) { try await self.picking() }
        await test("tải file nhiều khúc") { try await self.bigFile() }
        await test("HLS ra MP4", seconds: 120) { try await self.hls(disguised: false) }
        await test("HLS giấu trong ảnh ra MP4", seconds: 120) { try await self.hls(disguised: true) }
        await test("HLS đứt giữa chừng", seconds: 150) { try await self.brokenHLS() }
        await test("tự mở lại trang lấy link mới", seconds: 200) { try await self.renewsFromPage() }
        await test("xem ngay HLS giấu trong ảnh", seconds: 90) { try await self.watch() }
        await test("điều khiển trình phát của trang", seconds: 120) { try await self.pageFilm() }
        await test("đọc trước tiếng phim đúng mốc giờ", seconds: 200) { try await self.soundTimes() }
        await test("tiếng MP4 qua mạng chậm ra nhanh", seconds: 60) { try await self.soundStartsFast() }
        await test("file đang tải phát qua máy chủ trong máy") { try await self.streaming() }
        await test("chỉnh chữ nghe được") { try self.speechText() }
        await test("file đăng nhập của Android") { try self.loginFile() }
        await test("gom bản cùng mã") { try self.versions() }
        await test("SubtitleCat: đọc trang, thứ tự phim Nhật") { try self.catPages() }
        await test("SubtitleCat: trang thật", seconds: 90) { try await self.catLive() }
        await test("thư mục phụ đề: cất, tìm, đổi tên, xoá") { try self.subtitleFolder() }
        await test("mở phim từ app Tệp: nhận ra kiểu ký, nhận bản chép") {
            func profile(_ id: String) -> Data {
                Data([0x30, 0x82, 0x01]) + Data("rác <?xml version=\"1.0\"?><plist version=\"1.0\"><dict><key>Entitlements</key><dict><key>application-identifier</key><string>\(id)</string></dict></dict></plist> đuôi".utf8)
            }
            guard AppSignature.id(in: profile("TEAM123.com.khac.app")) == "com.khac.app", AppSignature.id(in: profile("TEAM123.*")) == "*", AppSignature.id(in: Data("hỏng".utf8)) == nil else { throw Wrong(text: "đọc mã ký sai") }
            func copy(_ body: String) throws -> URL {
                let spot = URL.temporaryDirectory.appending(path: "phim chép thử.mp4")
                try Data(body.utf8).write(to: spot)
                return spot
            }
            let first = try LocalFiles.takeIn(copy("một")), again = try LocalFiles.takeIn(copy("một")), other = try LocalFiles.takeIn(copy("khác hẳn"))
            defer { [first, other].forEach { try? FileManager.default.removeItem(at: $0) } }
            guard first == again, other != first, !FileManager.default.fileExists(atPath: URL.temporaryDirectory.appending(path: "phim chép thử.mp4").path),
                  try String(contentsOf: other, encoding: .utf8) == "khác hẳn" else { throw Wrong(text: "\(first.lastPathComponent), \(again.lastPathComponent), \(other.lastPathComponent)") }
            return "ký lệch, ký chung, không rõ đều đúng; file trùng không chép hai lần"
        }
        await test("mở phim từ app Tệp: iOS biết loại file") {
            let mine = (Bundle.main.infoDictionary?["CFBundleDocumentTypes"] as? [JSONMap])?.first?["LSItemContentTypes"] as? [String] ?? []
            var seen: [String] = [], bad: [String] = []
            for ext in ["mp4", "mkv", "webm", "avi", "ts", "mov", "wmv", "flv", "rmvb"] {
                let type = UTType(filenameExtension: ext)
                seen.append("\(ext) \(type?.identifier ?? "?")")
                if let type, mine.contains(where: { UTType($0).map(type.conforms) ?? false }) { continue }
                bad.append(seen.last ?? ext)
            }
            guard bad.isEmpty else { throw Wrong(text: "app không nhận: " + bad.joined(separator: ", ")) }
            return seen.joined(separator: ", ")
        }
        await test("PikPak dịch: ghép lời gốc với bản dịch") { try self.pairedLines() }
        await test("PikPak dịch: chữ chạy theo phim", seconds: 150) { try await self.pikPakLive() }
        await test("phụ đề trang web: bắt, ghép mẩu HLS, bật khi xem", seconds: 60) { try await self.webSubtitles() }
        await test("bộ lọc uBlock: ghép file con") { try await self.filterParts() }
        await test("xoá phim rồi hoàn tác") { try self.setAside() }
        await test("so sánh hai phụ đề") { try await self.compareSubtitles() }
        await test("kiểu chữ: câu không mất dòng") {
            var count = 0
            for text in ["Hôm nay trời đẹp quá,\nmình đi dạo nhé!", "Ừ.", "Anh nói với em là chiều nay tàu cập bến muộn hai tiếng, nên cứ thong thả mà ăn cơm đã.", "今日はとても天気がいいですね"] {
                for font in SubtitleLook.fonts.map(\.value) {
                    var look = SubtitleLook()
                    look.font = font
                    for size in stride(from: CGFloat(13), to: 44, by: 2.3) {
                        for width in [CGFloat(300), 361, 393, 734.7, 852] {
                            let view = SubtitleLine.Canvas()
                            view.show(text, size, true, look)
                            let want = view.fit(width)
                            let got = CGSize(width: floor(want.width * 3) / 3, height: floor(want.height * 3) / 3)
                            count += 1
                            guard view.holds(got), got.width <= width else { throw Wrong(text: "mất dòng: phông \(font), cỡ \(size), khung \(width)") }
                        }
                    }
                }
            }
            return "\(count) kiểu đều đủ chỗ"
        }
        await test("chọn bộ dịch") { try await self.translatorChoice() }
        await test("trình phát: phụ đề sớm muộn", seconds: 60) { try await self.subtitleOffset() }
        await test("trình phát: cỡ và chỗ phụ đề trong phim", seconds: 120) { try await self.insideSubtitle() }
        await test("trình phát: tự sang tập kế", seconds: 120) { try await self.goesToNext() }
        await test("iPhone nghe: ghép dòng và báo lỗi", seconds: 330) { try await self.appleEar() }
        await test("trình phát: màn hình khoá và lặp đoạn", seconds: 120) { try await self.lockScreenAndLoop() }
        await test("bộ dịch: bảng tên riêng") { try await self.fixedNames() }
        await test("bộ dịch gặp mô hình hỏng", seconds: 90) { try await self.geminiTroubles() }
        await test("mô hình nặng bị tắt giữa chừng") {
            PickedEar.kind = .haas
            PickedEar.heavy(true)
            PickedEar.inBackground(true)
            guard PickedEar.recover() == nil, PickedEar.kind == .haas else { throw Wrong(text: "tắt ở nền mà bị tính là thiếu RAM") }
            PickedEar.inBackground(false)
            guard PickedEar.recover() != nil, PickedEar.kind == .foreign, PickedEar.recover() == nil else { throw Wrong(text: "không quay về SenseVoice") }
            PickedEar.heavy(false)
            return "tự quay về SenseVoice"
        }
        await test("cập nhật mô hình", seconds: 900) { try await self.updatesModel() }
        await test("tải mô hình nghe", seconds: 1200) {
            for model in SpeechModel.allCases {
                SpeechModels.shared.download(model)
                while true {
                    if SpeechModels.shared.isReady(model) { break }
                    if case let .failed(why) = SpeechModels.shared.state(model) { throw Wrong(text: model.name + ": " + why) }
                    try await Task.sleep(for: .milliseconds(300))
                }
            }
            return "đủ \(SpeechModel.allCases.count) mô hình"
        }
        await test("đọc tiếng tới hết phim", seconds: 150) { try await self.soundEnd() }
        await test("phụ đề AI nghe tiếng Anh", seconds: 240) { try await self.hearFilm() }
        await test("phụ đề AI trong trình phát", seconds: 120) { try await self.playWithAI() }
        for (file, kind, words) in [("vi", HeardFilm.Kind.vietnamese, ["chào", "đẹp", "cảng"]), ("ja", .foreign, ["天気", "駅"]), ("ja", .moonshine, ["天気", "駅"]), ("ja", .haas, ["天気", "駅"]), ("ja", .nano, ["天気", "駅"]), ("vi", .nano, ["chào", "đẹp", "cảng"]), ("ja", .tiny, ["天気", "駅"]), ("vi", .tiny, ["chào", "đẹp", "cảng"])] {
            await test("nghe tiếng \(file) bằng \(kind.ear)", seconds: 240) { try await self.hearShort(file, kind, words) }
        }
        await test("nghe tiếng Nhật có tiếng Anh lẫn ở đầu", seconds: 200) { try await self.mixedStart() }
        await test("nhận ra tiếng Nhật rồi tự đổi sang Nano", seconds: 400) { try await self.switchesToNano() }
        await test("Telegram trả lời", seconds: 60) { try await self.telegram() }
        await test("link chia sẻ PikPak") { try self.shareLinks() }
        await test("đọc tin Telegram") { try self.telegramWords() }
        await test("Telegram hiểu mọi yêu cầu của màn chat", seconds: 60) { try await self.telegramAsks() }
        await test("cắt dòng tiếng Nhật") {
            let slow = "30歳になるまでに30歳になります"
            let long = ["あれなんか出てますかあれなんかテンションの作品の中で2人でプレイしてます2人とも全部そうです今言ったの。",
                        "自分より上しかほとんどいなかった例えばファンの方もそうですね。高校卒業して就職してから20歳とか来てくださった方々とか",
                        "分からないって気持ちよくて気持ちよくて苦しいぐらいの方が見たい。そうですね。", slow,
                        "今天天气非常好我们一起去公园散步然后再去吃饭好不好你觉得怎么样呢朋友们", "はい。", "。", String(repeating: "あ", count: 36)]
            for text in long {
                let parts = LineCut.split(text, ms: Int64(text.count) * 250)
                guard parts.joined() == text, parts.allSatisfy({ !$0.isEmpty && $0.count <= 31 && (parts.count == 1 || !"。、ィー".contains($0.first ?? "。")) }) else {
                    throw Wrong(text: "cắt sai: " + parts.joined(separator: " / "))
                }
            }
            let first = LineCut.split(long[0], ms: 15_000)
            guard !first.contains(where: { $0.hasSuffix("プ") }), LineCut.split(slow, ms: 16_000).count == 2,
                  LineCut.split("Well, I was thinking about it for a while, and then I called him to say that it was over.", ms: 0).count >= 2 else { throw Wrong(text: "cắt giữa từ: \(first)") }
            // Nói 2 giây, im 8 giây, nói 2 giây: dòng đầu tắt khi hết nói, dòng sau chờ tới lúc nói tiếp.
            let sound = (0..<(16_000 * 12)).map { i -> Float in (i < 32_000 || i > 160_000 ? 0.2 : 0.002) * Float.random(in: -1...1) }
            let when = LineCut.times(["あいうえおかきく", "けこさしすせそた"], from: 5000, to: 17_000, voice: LineCut.voice(sound, from: 0, said: sound.count))
            guard abs(when[0].end - 7300) < 150, abs(when[1].start - 15_000) < 150, when[1].end == 17_000,
                  LineCut.voice([Float](repeating: 0, count: 32_000), from: 0, said: 32_000) == nil, LineCut.voice([], from: 0, said: 0) == nil else { throw Wrong(text: "chia giờ sai: \(when)") }
            return first.joined(separator: " / ")
        }
        await test("TinyASR: cắt mẩu hội thoại") {
            // 10 giây tiếng đều, có ba chỗ im: phải cắt đúng vào chỗ im.
            var sound = (0..<160_000).map { Float(sin(Double($0) * 0.2)) * 0.5 }
            for hole in [32_000, 72_000, 112_000] { for i in hole..<(hole + 3200) { sound[i] = 0 } }
            let at = TalkCut.cuts(sound)
            guard at.first == 0, at.last == 160_000, [32_000, 72_000, 112_000].allSatisfy({ hole in at.contains { $0 >= hole && $0 <= hole + 3200 } }),
                  zip(at, at.dropFirst()).allSatisfy({ $1 - $0 <= 48_000 }) else { throw Wrong(text: "cắt ở \(at)") }
            let parts = [("そうですね。", 0), ("今日は映画を見に。", 2), ("行きますか？", 4), ("はい。", 6)].map { TalkCut.Part(from: $1 * 16_000, to: ($1 + 2) * 16_000, text: $0) }
            let lines = TalkCut.lines(parts).map(\.text)
            guard lines == ["そうですね、今日は映画を見に", "行きますか？", "はい"], TalkCut.isBetter(parts, than: "そうですね。"), !TalkCut.isBetter([parts[0]], than: "そうですねえ。") else { throw Wrong(text: "ghép: \(lines)") }
            return "cắt \(at.count - 1) mẩu"
        }
        await test("vá lỗi: phụ đề nhận đúng phim") { try self.rightFilm() }
        await test("vá lỗi: lưu phụ đề AI không đè file khác") { try self.keepsOthers() }
        await test("vá lỗi: phụ đề HLS thiếu mẩu đầu, cắt dòng có số") { try self.missingFirstPiece() }
        await test("vá lỗi: địa chỉ trong nhà, mã trang tra cứu, lỗi nhất thời") { try self.smallRules() }
        await test("vá lỗi: mất mạng không mất lượt Gemini", seconds: 30) { try await self.offlineGemini() }
        await test("vá lỗi: máy chủ bận thì tải tiếp", seconds: 150) { try await self.busyServer() }
        await test("vá lỗi: trang đổi phim mà không tải lại", seconds: 120) { try await self.pageTurns() }
        await test("vá lỗi: mở lại phim giữ rãnh đã chọn", seconds: 90) { try await self.keepsTracks() }
        await test("vá lỗi: đọc file phụ đề khó") { try self.oddSubtitleFiles() }
        await test("vá lỗi: phụ đề HLS cắt khúc, cookie, tên dài, bảng tên đầy, không cất được", seconds: 40) { try await self.subtitleOdds() }
        await test("vá lỗi: lưu phụ đề có câu bộ dịch không chịu") { try await self.refusedLines() }
        await test("vá lỗi: tập kế, link dán, địa chỉ NAS, FTP, lỗi PikPak") { try self.laterRules() }
        await test("vá lỗi: file trên máy chủ đã thay") { try await self.changedFile() }
        await test("vá lỗi: danh sách bỏ phim đã xoá, hoàn tác thì trả lại") { try self.goneFilm() }
        await test("vá lỗi: Gemini cấm riêng một mô hình, qBittorrent 409") { try await self.refusals() }
        await test("vá lỗi: ngoại lệ của luật ẩn, quy tắc tự viết sai") { try await self.hideExceptions() }
        await test("lưu phụ đề đang nghe dở") {
            let name = "ZZZQ-777.dang-do.thu.goc"
            let film = PlayItem(source: .local, fileId: "ZZZQ-777.mp4", folderId: "", name: "ZZZQ-777.mp4")
            try SavedSubtitles.keep(Data(WebSubtitles.srt([Cue(start: 1000, end: 2000, text: "あ")]).utf8), name: name, for: film)
            let file = SavedSubtitles.folder.appending(path: name + ".srt")
            defer { try? FileManager.default.removeItem(at: file) }
            guard try String(contentsOf: file, encoding: .utf8).contains("00:00:01,000 --> 00:00:02,000"), !SavedSubtitles.list(film).contains(where: { $0.lastPathComponent == file.lastPathComponent }),
                  SavedSubtitles.all().contains(where: { $0.lastPathComponent == file.lastPathComponent }) else { throw Wrong(text: "file dở bị nhận làm phụ đề của phim, hoặc không thấy file") }
            return "ghi được, không tự mở nhầm"
        }
        await test("TinyASR: ghép chữ và nhận tiếng phim") {
            let text = TinyRecognizer.text([#"[{"text":"舞い。","start":0,"end":1},{"text":".看板も","start":1,"end":2,"join":true}]"#, #"[{"text":"あり","join":true}]"#])
            guard text == "舞い。看板もあり" else { throw Wrong(text: "ghép ra: " + text) }
            var few = FilmTally(), noise = FilmTally(), mixed = FilmTally()
            few.line("ja", 0.9)
            for _ in 0..<12 { noise.line("en", 0.03) }
            for (code, sure) in [("ko", 0.3), ("ja", 0.9), ("ja", 0.95), ("ja", 0.9)] { mixed.line(code, sure) }
            guard few.known(false) == "", few.known(true) == "ja", noise.known(true) == "", noise.isFull, mixed.known(false) == "ja" else { throw Wrong(text: "chốt tiếng sai") }
            return text
        }
        await test("mã phim trong tên file") {
            let cases: [(String, String?)] = [
                ("trang.com@ABC-123.mp4", "ABC-123"), ("abc00123 1080p x265.mkv", "ABC-123"), ("1abc00045.mp4", "ABC-045"), ("FC2 PPV 1234567.mp4", "FC2-PPV-1234567"),
                ("Tập 12 1080p WEB-DL.mkv", nil), ("tap 05.mp4", nil), ("ABC 123 FHD.mp4", "ABC-123"), ("abc-123.mp4", "ABC-123"), ("Phim hay 2024 HEVC.mp4", nil), ("[Nhom] ABCD-1234-C.mp4", "ABCD-1234"),
            ]
            for (name, code) in cases where MovieCode.find(name) != code { throw Wrong(text: "\(name) ra \(MovieCode.find(name) ?? "không có")") }
            for (name, words) in [("ABC-123【Ten Dien Vien-Ten Phim】Chu dai o sau.mp4", "ABC-123"), ("Phim.Hay.2024.1080p.WEB-DL.mkv", "Phim Hay 2024")] where SubtitleCat.words(for: name) != words {
                throw Wrong(text: "ô tìm SubtitleCat: \(name) ra \(SubtitleCat.words(for: name))")
            }
            return "\(cases.count) tên"
        }
        await test("đọc trang thông tin phim") {
            let html = #"<h3>ABC-123 Tên gốc &amp; phụ</h3><a class="bigImage" href="/pics/b.jpg"><img></a><p><span class="header">Release Date:</span> 2024-05-06</p><p><span class="header">Length:</span> 120min</p><p><span class="header">Studio:</span> <a href="x">Hãng A</a></p><span class="genre"><label><input type="checkbox"><a href="g">Drama</a></label></span><div class="star-name"><a href="s">Tên B</a></div>"#
            guard let m = MovieSources.read(html, code: "ABC-123", root: "https://x.y"), m.original == "Tên gốc & phụ", m.cover == "https://x.y/pics/b.jpg",
                  m.date == "2024-05-06", m.minutes == 120, m.maker == "Hãng A", m.tags == ["Drama"], m.actors == ["Tên B"] else { throw Wrong(text: "đọc sai") }
            return "đúng các mục"
        }
        await test("tra thông tin phim thật", seconds: 60) {
            guard let m = try await MovieSources.find("IPZZ-991") else { throw Wrong(text: "không nguồn nào có") }
            return "nguồn \(m.source), có tên: \(!m.name.isEmpty), có ảnh: \(!m.cover.isEmpty), đã dịch: \(!m.vietnamese.isEmpty)"
        }
        await test("quy tắc chặn riêng", seconds: 30) {
            let blocker = AdBlocker()
            await blocker.setOwn("||quangcao.example^\ntrang.vn##div.ads-box.big\ntrang.vn###khung\n! ghi chú")
            guard blocker.ownError == nil, blocker.rules.count == 1, blocker.ownCount == 3, blocker.ownCount(on: "trang.vn") == 2 else {
                throw Wrong(text: "\(blocker.ownError ?? "") \(blocker.rules.count) \(blocker.ownCount)")
            }
            await blocker.setOwn("")
            return "3 quy tắc"
        }
        await test("phát thẳng file gốc") {
            let spot = URL.temporaryDirectory.appending(path: "phim ngoài.mp4")
            try Data(count: 1000).write(to: spot)
            let before = try await LocalFiles.list("").count
            guard let link = try LinkedFiles.shared.add(spot) else { throw Wrong(text: "không nhớ được") }
            let model = Catalog(pikpak: PikPakModel(), nas: NasModel())
            let play = try await model.links(for: LinkedFiles.shared.item(for: link))
            guard play.first?.url.resolvingSymlinksInPath() == spot.resolvingSymlinksInPath(), try await LocalFiles.list("").count == before else { throw Wrong(text: "mở nhầm chỗ hoặc có chép") }
            let inside = LocalFiles.url("trong.mp4")
            try Data(count: 10).write(to: inside)
            defer { try? FileManager.default.removeItem(at: inside) }
            guard try LinkedFiles.shared.add(inside) == nil else { throw Wrong(text: "file trong app cũng bị nhớ") }
            return "đúng file gốc, không chép"
        }
        await test("đổi .ts cũ sang MP4", seconds: 60) {
            var film = Data()
            for i in 0..<3 { film += try await self.get(Self.samples + "fileSequence\(i).ts").0 }
            try film.write(to: LocalFiles.url("cũ.ts"))
            TSConverter.shared.convert("cũ.ts", keepsOld: false) {}
            while TSConverter.shared.working != nil { try await Task.sleep(for: .milliseconds(200)) }
            let names = try await LocalFiles.list("").map(\.name)
            guard names.contains("cũ.mp4"), !names.contains("cũ.ts") else { throw Wrong(text: names.joined(separator: ", ")) }
            return TSConverter.shared.message ?? ""
        }
        for server in [SelfTestData.ftp, SelfTestData.dav] {
            await test("NAS \(server.kind.rawValue): xem thư mục, tải, tìm", seconds: 60) { try await self.nas(server) }
        }
        await test("qBittorrent", seconds: 30) {
            let model = NasModel()
            let client = try model.qbittorrent(SelfTestData.ftp)
            guard try await client.version() == "v4.6.7" else { throw Wrong(text: "sai phiên bản") }
            try await client.add("magnet:?xt=urn:btih:abc&dn=thử")
            try await client.stop("a1")
            let list = try await client.list()
            guard list.count == 3, list.first(where: { $0.id == "a1" })?.isStopped == true, list.first?.name.contains("dn=thử") == true else { throw Wrong(text: "\(list.map(\.status))") }
            try await client.start("a1")
            try await client.remove("c3", files: false)
            var wrong = SelfTestData.ftp
            wrong.qbPassword = "sai"
            do { _ = try await model.testQBittorrent(wrong) } catch let error as NasError where error.text.contains("Sai tên") {
                return try await client.list().map(\.status).joined(separator: " | ")
            }
            throw Wrong(text: "mật khẩu sai mà vẫn vào")
        }
        await test("đo tốc độ") {
            let meter = ByteMeter()
            guard let url = URL(string: "https://speed.cloudflare.com/__down?bytes=50000000") else { return "" }
            let pull = Task { try await meter.download(URLRequest(url: url), lines: 4) }
            try await Task.sleep(for: .seconds(3))
            pull.cancel()
            guard meter.total > 1_000_000 else { throw Wrong(text: "\(meter.total) byte") }
            return "\(meter.total / 1_000_000 * 8 / 3) Mb/s"
        }
        let library = URL.libraryDirectory
        for case let name as String in FileManager.default.enumerator(atPath: library.path) ?? .init() where name.lowercased().contains("webkit") && name.split(separator: "/").count < 5 {
            write("thư mục web: " + name)
        }
        write("cửa sổ nhỏ trên máy này: \(FloatingWindow.isSupported)")
        await test("yt-dlp bật được", seconds: 90) { try await YtDlp.shared.version() }
        await test("yt-dlp đọc archive.org", seconds: 120) {
            let films = try await YtDlp.shared.extract("https://archive.org/details/BigBuckBunny_124", referer: "", cookies: "")
            guard let best = films.first?.choices.first else { throw Wrong(text: "không thấy phim") }
            return "\(films.count) phim, \(best.label), \(best.url.prefix(60))"
        }
        await test("yt-dlp báo trang lạ", seconds: 60) {
            do {
                _ = try await YtDlp.shared.extract("https://example.com/", referer: "", cookies: "")
            } catch let error as NasError { return error.text }
            throw Wrong(text: "không báo lỗi")
        }
        await test("yt-dlp cập nhật", seconds: 90) { try await YtDlp.shared.update() ?? "đang mới nhất" }
        old.save()
        write("XONG")
    }

    private func nas(_ server: NasServer) async throws -> String {
        let connection = NasConnection(server)
        guard let folder = try await connection.list("").first(where: { $0.name == "Phim bộ" }), folder.isFolder else { throw Wrong(text: "không thấy thư mục") }
        let files = try await connection.list(folder.path)
        guard let film = files.first(where: { $0.name == "Tập 2.mp4" }), film.size == 22_400_000 else { throw Wrong(text: files.map(\.name).joined(separator: ", ")) }
        let got = try await NasDownload.run(try await connection.source(film.path), folder: try self.folder("nas"), meter: DownloadMeter())
        let sum = SHA256.hash(data: try Data(contentsOf: got)).map { String(format: "%02x", $0) }.joined()
        let whole = SHA256.hash(data: (0..<700_000).reduce(into: Data()) { out, _ in out.append(contentsOf: SHA256.hash(data: Data("x".utf8))) }).map { String(format: "%02x", $0) }.joined()
        guard sum == whole else { throw Wrong(text: "nội dung tải về khác") }
        // Đứt giữa chừng rồi tải tiếp (FTP).
        if server.kind == .ftp {
            let part = try self.folder("nas2")
            try Data(contentsOf: got).prefix(9_000_001).write(to: part.appending(path: "file.part"))
            try "22400000".write(to: part.appending(path: "ftp-size"), atomically: true, encoding: .utf8)
            let again = try await NasDownload.run(try await connection.source(film.path), folder: part, meter: DownloadMeter())
            guard try Data(contentsOf: again) == Data(contentsOf: got) else { throw Wrong(text: "tải tiếp bị sai") }
        }
        let model = NasModel()
        let found = try await model.find("/srv/disk/data/Phim bộ/Tập 2.mp4", in: connection)
        return "\(film.size) byte khớp, tìm ra “\(found.path)”"
    }

    // MARK: - Mạng thất thường (HANDOFF 33, 34)

    /// Máy giả chen giữa như bộ lọc của nhà mạng: nhận gói chào rồi cắt, hoặc im lặng.
    private final class Censor: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        private var port: LocalPort!
        private var held: [NWConnection] = []

        init(cuts: Bool) {
            port = LocalPort("censor") { [weak self] link in
                guard let self else { return }
                self.lock.lock()
                self.count += 1
                self.held.append(link)
                self.lock.unlock()
                link.start(queue: self.port.queue)
                link.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { _, _, _, _ in if cuts { link.forceCancel() } }
            }
        }

        func start() async throws -> (String, UInt16) { ("127.0.0.1", try await port.start()) }
        var hits: Int {
            lock.lock()
            defer { lock.unlock() }
            return count
        }
    }

    /// Bộ lọc như Wi-Fi của Sơn (HANDOFF Android 15bk): ghép lại được lời chào đã tách, cho vài KB trả lời đi qua rồi
    /// cắt hoặc im. Hai mảnh cách nhau từ 0,25 giây thì nó thôi chờ, để kết nối đi thật.
    private final class Filter: @unchecked Sendable {
        private let lock = NSLock()
        private var port: LocalPort!
        private var held: [NWConnection] = []
        private var count = 0
        private let isQuiet: Bool

        private final class Flow {
            var have = Data(), last = Date(), gap: TimeInterval = 0, turn = 0
            var far: NWConnection?
            var isBlocked = false
        }

        private let host: String

        init(isQuiet: Bool, host: String = "example.com") {
            self.isQuiet = isQuiet
            self.host = host
            port = LocalPort("filter") { [weak self] link in
                guard let self else { return }
                self.lock.withLock { self.held.append(link) }
                link.start(queue: self.port.queue)
                self.listen(link, Flow())
            }
        }

        func start() async throws -> (String, UInt16) { ("127.0.0.1", try await port.start()) }
        var blocked: Int { lock.withLock { count } }

        private func listen(_ link: NWConnection, _ flow: Flow) {
            link.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, complete, error in
                if let data, !data.isEmpty {
                    if let far = flow.far {
                        far.send(content: data, completion: .contentProcessed { _ in })
                    } else {
                        if !flow.have.isEmpty { flow.gap = max(flow.gap, Date().timeIntervalSince(flow.last)) }
                        flow.have += data
                        flow.last = Date()
                        flow.turn += 1
                        let turn = flow.turn
                        self.port.queue.asyncAfter(deadline: .now() + 0.7) {
                            guard turn == flow.turn, flow.far == nil, !flow.isBlocked else { return }
                            flow.gap >= 0.25 ? self.relay(link, flow) : self.block(link)
                            flow.isBlocked = flow.far == nil
                        }
                    }
                }
                if complete || error != nil { return flow.far?.cancel() ?? () }
                self.listen(link, flow)
            }
        }

        private func block(_ link: NWConnection) {
            lock.withLock { count += 1 }
            let part: [UInt8] = [0x16, 3, 3, 0x10, 0] + [UInt8](repeating: 2, count: 1381)
            link.send(content: Data(part), completion: .contentProcessed { _ in
                if !self.isQuiet { self.port.queue.asyncAfter(deadline: .now() + 0.05) { link.forceCancel() } }
            })
        }

        private func relay(_ link: NWConnection, _ flow: Flow) {
            let far = NWConnection(host: NWEndpoint.Host(host), port: 443, using: .tcp)
            flow.far = far
            lock.withLock { held.append(far) }
            far.start(queue: port.queue)
            far.send(content: flow.have, completion: .contentProcessed { _ in })
            pump(far, link)
        }

        private func pump(_ from: NWConnection, _ to: NWConnection) {
            from.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, complete, error in
                if let data { to.send(content: data, completion: .contentProcessed { _ in }) }
                if complete || error != nil { return to.cancel() }
                self.pump(from, to)
            }
        }
    }

    private func networkTests() async {
        let tunnel = WebTunnel.shared, page = "https://example.com/"
        func fresh() async {
            tunnel.change(.init())
            tunnel.detours = [:]
            await tunnel.apply()
            tunnel.sweepForTest()
        }
        func timed() async throws -> Double {
            let start = Date()
            let (data, status) = try await self.get(page)
            guard status == 200, !data.isEmpty else { throw Wrong(text: "mã \(status)") }
            return Date().timeIntervalSince(start)
        }
        /// Lần đầu phải tự tìm ra đường, lần hai phải đi thẳng đường đã nhớ.
        func detoured(_ place: (String, UInt16), _ censor: Censor?, first: Double) async throws -> String {
            await fresh()
            tunnel.detours = ["machine|example.com": place]
            let one = try await timed()
            guard let way = tunnel.routes.route("www.example.com")?.way, way != "machine" else { throw Wrong(text: "không nhớ đường đã vào được") }
            let hits = censor?.hits ?? 0
            tunnel.sweepForTest()
            let two = try await timed()
            guard censor?.hits ?? 0 == hits else { throw Wrong(text: "lần hai vẫn thử đường bị chặn") }
            guard one < first, two < 4 else { throw Wrong(text: String(format: "chậm: %.1f rồi %.1f giây", one, two)) }
            return String(format: "lần đầu %.1f giây, lần hai %.1f giây, nhớ \(way)", one, two)
        }
        await test("mạng: bị cắt sau gói đầu") {
            let censor = Censor(cuts: true)
            return try await detoured(try await censor.start(), censor, first: 6)
        }
        await test("mạng: máy chủ giả im lặng") {
            let censor = Censor(cuts: false)
            return try await detoured(try await censor.start(), censor, first: 16)
        }
        await test("mạng: địa chỉ giả không tới được") { try await detoured(("10.255.255.1", 443), nil, first: 12) }
        await test("mạng: mọi đường đều bị cắt") {
            await fresh()
            let censor = Censor(cuts: true)
            let place = try await censor.start()
            tunnel.detours = ["machine|example.com": place, "adguard|example.com": place, "cloudflare|example.com": place]
            let start = Date()
            guard (try? await self.get(page)) == nil else { throw Wrong(text: "vẫn vào được") }
            let took = Date().timeIntervalSince(start)
            guard censor.hits >= 3, took < 15, tunnel.routes.route("example.com") == nil else { throw Wrong(text: "\(censor.hits) lần thử, \(took) giây") }
            return "đã thử \(censor.hits) lần rồi báo lỗi"
        }
        await test("mạng: cổng trong máy bị chiếm thì đổi cổng") {
            await fresh()
            tunnel.change(.init(rescues: false)) // để trình duyệt đi qua cổng
            await tunnel.apply()
            guard let old = tunnel.port else { throw Wrong(text: "proxy chưa mở") }
            await tunnel.loseForTest()
            let other = socket(AF_INET, SOCK_STREAM, 0)
            defer { Darwin.close(other) }
            var yes: Int32 = 1 // cổng vừa đóng còn dấu kết nối cũ, không có dòng này thì không chiếm được
            setsockopt(other, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
            var place = sockaddr_in()
            place.sin_family = sa_family_t(AF_INET)
            place.sin_port = old.bigEndian
            place.sin_addr.s_addr = inet_addr("127.0.0.1")
            let taken = withUnsafePointer(to: &place) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(other, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
            }
            Darwin.listen(other, 5)
            async let one: Void = tunnel.apply()
            async let two: Void = tunnel.apply()
            _ = await (one, two)
            guard let new = tunnel.port else { throw Wrong(text: "không mở lại được") }
            guard taken != 0 || new != old else { throw Wrong(text: "vẫn trỏ vào cổng của người khác") }
            _ = try await timed()
            _ = try await self.browser()
            return "cổng \(taken == 0 ? "đã bị chiếm" : "chưa bị chiếm"), \(old == new ? "mở lại cổng cũ" : "đổi sang cổng mới"), trang mở được"
        }
        await test("mạng: trang hỏng thì tự tải lại") {
            await fresh()
            tunnel.change(.init(rescues: false)) // để trình duyệt đi qua cổng
            await tunnel.apply()
            await tunnel.loseForTest()
            let tab = BrowserTab(browser: nil)
            defer { tab.sleep() }
            guard let url = URL(string: page) else { return "" }
            tab.open(url)
            while tab.title != "Example Domain" {
                if let failure = tab.failure { throw Wrong(text: failure) }
                try await Task.sleep(for: .milliseconds(100))
            }
            return "tự mở lại cổng và tải lại"
        }
        await test("mạng: quay lại app thì dọn kết nối cũ") {
            await fresh()
            _ = try await timed()
            let before = tunnel.liveForTest
            tunnel.sweepForTest()
            guard before > 0, tunnel.liveForTest == 0 else { throw Wrong(text: "\(before) rồi còn \(tunnel.liveForTest)") }
            _ = try await timed()
            return "đóng \(before), nối lại được"
        }
        await test("mạng: DNS chỉ dùng cho trang bị chặn") {
            await fresh()
            tunnel.change(.init(dns: "cloudflare", everywhere: false))
            let plain = tunnel.attempts(for: "example.com").map(\.way.id)
            guard plain.first == "machine", plain.dropFirst().first == "cloudflare" else { throw Wrong(text: "\(plain)") }
            let censor = Censor(cuts: true)
            tunnel.detours = ["machine|example.com": try await censor.start()]
            _ = try await timed()
            let had = tunnel.routes.route("example.com")?.way
            tunnel.change(.init(dns: "cloudflare"))
            let all = tunnel.attempts(for: "example.org").map(\.way.id)
            guard had == "cloudflare", censor.hits > 0, all.first == "cloudflare", !all.contains("machine") else { throw Wrong(text: "\(had ?? "không nhớ"), \(all)") }
            return "bị chặn thì sang cloudflare và nhớ"
        }
        await test("mạng: không DNS nào trả lời thì hỏi DNS của máy") {
            await fresh()
            tunnel.change(.init(dns: "adguard"))
            await tunnel.apply()
            tunnel.silencesDNS = true
            defer { tunnel.silencesDNS = false }
            let took = try await timed()
            guard let way = tunnel.routes.route("example.com")?.way, way == "machine" else { throw Wrong(text: "không nhớ cách đã vào được") }
            return String(format: "vào được sau %.1f giây", took)
        }
        await test("mạng: đường vòng nào cũng bị cắt thì đi như Safari") {
            await fresh()
            tunnel.change(.init(dns: "adguard"))
            await tunnel.apply()
            let censor = Censor(cuts: true)
            let place = try await censor.start()
            for id in ["adguard", "cloudflare", "google"] { tunnel.detours[id + "|example.com"] = place }
            let took = try await timed()
            guard censor.hits > 2, tunnel.routes.route("example.com")?.way == "machine" else { throw Wrong(text: "\(censor.hits) lần bị cắt") }
            return String(format: "bị cắt \(censor.hits) lần rồi vẫn vào được, %.1f giây", took)
        }
        await test("mạng: kết nối tới DNS chết giữa chừng thì hỏi lại ngay") {
            await fresh()
            tunnel.change(.init(dns: "adguard", rescues: false))
            await tunnel.apply()
            for host in ["https://www.wikipedia.org/robots.txt", "https://www.python.org/robots.txt", "https://www.debian.org/robots.txt", "https://www.apache.org/robots.txt"] {
                // Cắt mọi kết nối đang mở, kể cả kết nối tới DNS, rồi hỏi trang mới ngay.
                tunnel.sweepForTest()
                _ = try await self.get(host)
            }
            return "4 trang mới đều hỏi được AdGuard"
        }
        await test("mạng: đổi cài đặt lúc đang hỏi DNS và đang tải", seconds: 90) {
            let done = await withTaskGroup(of: Bool.self) { group in
                for i in 0..<120 {
                    group.addTask {
                        try? await Task.sleep(for: .milliseconds(i * 25))
                        // Tên miền không có thật thì hỏi hai câu trên cùng một phiên.
                        _ = await tunnel.find("khong-co-\(i).example.com", .dns(SecureDNS.all[i % 2 == 0 ? 0 : 2]))
                        return (try? await self.get("https://example.com/?\(i)")) != nil
                    }
                }
                for i in 0..<30 {
                    tunnel.change(.init(cuts: i % 2 == 0, dns: i % 3 == 0 ? "adguard" : "cloudflare"))
                    await tunnel.apply()
                    if i % 4 == 0 { tunnel.sweepForTest() }
                    try? await Task.sleep(for: .milliseconds(100))
                }
                return await group.reduce(0) { $0 + ($1 ? 1 : 0) }
            }
            return "app không văng, \(done)/120 lần tải xong"
        }
        func filtered(_ filter: Filter, _ host: String = "example.com") async throws {
            await fresh()
            let place = try await filter.start()
            for id in ["machine", "adguard", "cloudflare", "google"] { tunnel.detours[id + "|" + host] = place }
        }
        for isQuiet in [false, true] {
        await test("mạng: có trả lời rồi \(isQuiet ? "im" : "bị cắt") thì trang tự đổi sang kiểu tách có nghỉ", seconds: 100) {
            // WebKit còn giữ kết nối thẳng tới example.com từ bài trước, nên dùng tên khác.
            let host = isQuiet ? "example.net" : "example.org"
            let filter = Filter(isQuiet: isQuiet, host: host)
            try await filtered(filter, host)
            tunnel.routes.network = "Wi-Fi"
            tunnel.routes.mark(host, .bypass)
            await tunnel.apply()
            let tab = BrowserTab(browser: nil)
            defer { tab.sleep() }
            guard let url = URL(string: "https://\(host)/") else { return "" }
            let start = Date()
            tab.open(url)
            while tab.title != "Example Domain" {
                if let failure = tab.failure { throw Wrong(text: failure) }
                try await Task.sleep(for: .milliseconds(100))
            }
            let took = Date().timeIntervalSince(start), hits = filter.blocked, bad = tunnel.routes.badCuts(host)
            guard bad.isSuperset(of: ["both", "tcp", "many"]), tunnel.routes.route(host)?.cut == "slow" else {
                throw Wrong(text: "bị cắt: \(bad), nhớ \(tunnel.routes.route(host)?.cut ?? "không")")
            }
            tunnel.sweepForTest()
            _ = try await self.get("https://\(host)/")
            guard filter.blocked == hits else { throw Wrong(text: "lần sau vẫn thử kiểu đã bị cắt") }
            // Sang mạng khác thì bắt đầu lại, về mạng cũ thì vẫn nhớ.
            tunnel.routes.network = "4G/5G"
            guard tunnel.routes.route(host) == nil, tunnel.attempts(for: host).first?.cut == .both else { throw Wrong(text: "4G dùng cách của Wi-Fi") }
            tunnel.routes.network = "Wi-Fi"
            guard tunnel.attempts(for: host).first?.cut == .slow else { throw Wrong(text: "về Wi-Fi thì quên") }
            return String(format: "bị cắt \(hits) lần, trang tự vào được sau %.1f giây bằng kiểu slow, nhớ riêng cho Wi-Fi", took)
        }
        }
        await test("mạng: có trả lời rồi im thì không chờ hết giờ") {
            let filter = Filter(isQuiet: true)
            try await filtered(filter)
            let start = Date()
            guard (try? await self.get(page)) == nil else { throw Wrong(text: "vẫn vào được") }
            let took = Date().timeIntervalSince(start)
            guard took < 30, tunnel.routes.badCuts("example.com").contains("both") else { throw Wrong(text: "sau \(Int(took)) giây: \(tunnel.routes.badCuts("example.com"))") }
            return String(format: "bỏ sau %.1f giây", took)
        }
        await test("mạng: nhật ký ghi số byte") {
            await fresh()
            _ = try await timed()
            tunnel.sweepForTest()
            try await Task.sleep(for: .milliseconds(500))
            let text = await NetLog.shared.text()
            guard let line = text.split(whereSeparator: \.isNewline).last(where: { $0.contains("example.com đóng sau") }), !line.contains("nhận 0 B") else { throw Wrong(text: "không thấy dòng đóng") }
            guard text.contains("HỎNG giữa lúc bắt tay") else { throw Wrong(text: "không ghi kiểu bị cắt") }
            return String(line.drop { $0 != "e" })
        }
        await test("mạng: tách kiểu nào cũng bị cắt thì gửi nguyên gói") {
            await fresh()
            let all = tunnel.attempts(for: "example.com")
            guard all.count == 9, all.last?.cut == nil, all.dropLast().allSatisfy({ $0.cut != nil }) else { throw Wrong(text: "\(all.count) lần thử") }
            return "\(all.count) lần thử, lần cuối để nguyên"
        }
        await test("mạng: trình duyệt trỏ vào cổng chết, như video của Sơn", seconds: 60) {
            await fresh()
            tunnel.change(.init(rescues: false))
            await tunnel.apply()
            // Cổng của app vẫn tốt nhưng trình duyệt trỏ vào chỗ không ai nghe. Kho riêng để không còn kết nối cũ nào đỡ hộ.
            tunnel.mislead(to: 9)
            defer { Task { await tunnel.apply(again: true) } }
            let start = Date()
            do {
                _ = try await self.opens("https://www.google.com/", isClean: true)
                throw Wrong(text: "vẫn mở được, bài thử không dựng đúng lỗi")
            } catch let error as Wrong where error.text.contains("hỏng") { self.write("  trang trần: \(error.text)") }
            // Thẻ thật của app thì phải tự thoát ra.
            for page in ["https://www.iana.org/", "https://www.wikipedia.org/", "https://www.google.com/"] {
                tunnel.sweepForTest()
                tunnel.mislead(to: 9)
                let tab = BrowserTab(browser: nil)
                defer { tab.sleep() }
                guard let url = URL(string: page) else { return "" }
                tab.open(url)
                while tab.title.isEmpty {
                    if let failure = tab.failure { throw Wrong(text: "\(page) \(failure)") }
                    try await Task.sleep(for: .milliseconds(100))
                }
            }
            return String(format: "trang trần hỏng ngay, thẻ của app tự vào lại cả 3 trang, %.1f giây", Date().timeIntervalSince(start))
        }
        await test("mạng: đổi cài đặt thì trang nào cũng thấy") {
            let choice = NetChoice.shared, old = choice.setting
            defer { choice.setting = old }
            choice.setting.dns = "cloudflare"
            guard tunnel.setting.dns == "cloudflare", WebTunnel.Setting.load().dns == "cloudflare", choice.summary.hasPrefix("Cloudflare 1.1.1.1") else { throw Wrong(text: "chưa lưu") }
            return choice.summary
        }
        await test("mạng: nhật ký") {
            _ = try? await self.get(page + "bi-mat?ma=123")
            let text = await NetLog.shared.text()
            guard text.contains("example.com"), text.contains("đã nhớ cách này cho"), text.contains("HỎNG"), text.contains("TRANG example.com") else {
                throw Wrong(text: "thiếu dòng")
            }
            guard !text.contains("bi-mat"), !text.contains("ma=123") else { throw Wrong(text: "lộ đường dẫn trang") }
            text.split(whereSeparator: \.isNewline).suffix(45).forEach { self.write("  " + $0) }
            return "\(text.count) chữ, mạng \(tunnel.networkName)"
        }
        await fresh()
    }

    // MARK: - Mọi đường nối của trình duyệt (Sơn 26/12: "kiểm tra cái kết nối của trình duyệt luôn nhé")

    /// Mở trang thật bằng WebKit, đúng một lần, không có phần tự tải lại của `BrowserTab` che lỗi đi.
    private func opens(_ address: String, isClean: Bool = false, within limit: Double = 25) async throws -> Double {
        let config = WKWebViewConfiguration()
        if isClean {
            // Kho riêng thì WebKit phải nối mới. Kho chung còn giữ kết nối mở từ cài đặt trước, trang mở được mà không nói lên gì.
            let store = WKWebsiteDataStore.nonPersistent()
            store.proxyConfigurations = WKWebsiteDataStore.default().proxyConfigurations
            config.websiteDataStore = store
        }
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 700), configuration: config)
        let watch = PageWatch()
        web.navigationDelegate = watch
        guard let url = URL(string: address) else { return 0 }
        let start = Date()
        web.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData))
        while !watch.text.contains("hiện") {
            try await Task.sleep(for: .milliseconds(50))
            let took = Date().timeIntervalSince(start)
            guard !watch.text.contains("hỏng"), took < limit else {
                throw Wrong(text: "\(url.host ?? ""):\(watch.text), sau \(String(format: "%.1f", took)) giây")
            }
        }
        web.stopLoading()
        return Date().timeIntervalSince(start)
    }

    /// Trang nào đi HTTP/3, trang nào đi TCP. Máy GitHub chặn TCP tới cloudflare-quic.com (thu.yml) như Wi-Fi nhà Sơn.
    private func protocolTests() async {
        func trace(_ host: String, _ asks: Bool, _ store: WKWebsiteDataStore) async throws -> String {
            guard let url = URL(string: "https://\(host)/cdn-cgi/trace") else { throw Wrong(text: host) }
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
            request.assumesHTTP3Capable = asks
            let config = WKWebViewConfiguration()
            config.websiteDataStore = store
            let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 300, height: 300), configuration: config)
            let start = Date()
            web.load(request)
            while Date().timeIntervalSince(start) < 20 {
                try await Task.sleep(for: .milliseconds(50))
                if !web.isLoading {
                    let text = try? await web.evaluateJavaScript("document.body.innerText+'\\nhop='+((performance.getEntriesByType('navigation')[0]||{}).nextHopProtocol||'?')") as? String
                    let lines = (text ?? "").split(separator: "\n").filter { $0.hasPrefix("http=") || $0.hasPrefix("hop=") || $0.hasPrefix("ip=") && $0.contains(":") }
                    return lines.isEmpty ? "hỏng" : lines.joined(separator: " ") + String(format: " %.2f giây", Date().timeIntervalSince(start))
                }
            }
            return "20 giây chưa xong"
        }
        await test("đi thẳng: đo WebKit có nhớ HTTP/3 không", seconds: 100) {
            let store = WKWebsiteDataStore.nonPersistent()
            var out: [String] = []
            out.append("trước: " + (try await trace("cloudflare-quic.com", false, store)))
            out.append("xin: " + (try await trace("cloudflare-quic.com", true, store)))
            for _ in 0..<2 { out.append("sau: " + (try await trace("cloudflare-quic.com", false, store))) }
            // Kết nối cũ đóng rồi thì còn nhớ không.
            try await Task.sleep(for: .seconds(35))
            out.append("35 giây sau: " + (try await trace("cloudflare-quic.com", false, store)))
            return out.joined(separator: " | ")
        }
    }

    /// Tự vượt chặn bật: đi thẳng trước, hỏng mới qua cổng, qua cổng hỏng thì lại đi thẳng. `thu.yml` dựng mạng giả:
    /// cloudflare-quic.com bị cắt TCP còn HTTP/3 vẫn qua (như Wi-Fi nhà Sơn), www.debian.org bị DNS trả về 127.0.0.1,
    /// www.kernel.org bị trả về chỗ không ai trả lời.
    private func directTests() async {
        typealias Setting = WebTunnel.Setting
        let tunnel = WebTunnel.shared
        func begin(_ setting: Setting = .init()) async {
            tunnel.change(setting)
            tunnel.detours = [:]
            await tunnel.apply()
            tunnel.sweepForTest()
        }
        func open(_ page: String, within limit: Double) async throws -> (took: Double, used: String, tab: BrowserTab) {
            guard let url = URL(string: page) else { throw Wrong(text: page) }
            let tab = BrowserTab(browser: nil), start = Date(), had = await NetLog.shared.text().count
            func tell() async { await NetLog.shared.text().dropFirst(had).split(whereSeparator: \.isNewline).prefix(40).forEach { self.write("  " + String($0.prefix(300))) } }
            tab.open(url)
            while tab.protocolUsed.isEmpty {
                let took = Date().timeIntervalSince(start)
                if let failure = tab.failure { await tell(); tab.sleep(); throw Wrong(text: String(format: "\(failure), sau %.1f giây", took)) }
                if took > limit { await tell(); tab.sleep(); throw Wrong(text: "\(Int(limit)) giây chưa vào được") }
                try await Task.sleep(for: .milliseconds(50))
            }
            await tell()
            return (Date().timeIntervalSince(start), tab.protocolUsed, tab)
        }
        await test("đi thẳng: cài đặt có sẵn thì trang không qua cổng", seconds: 60) {
            await begin()
            let before = tunnel.served
            let (took, used, tab) = try await open("https://www.wikipedia.org/?lan=\(Int(Date().timeIntervalSince1970))", within: 50)
            defer { tab.sleep() }
            guard tunnel.served == before, tunnel.routes.path("www.wikipedia.org") == nil else { throw Wrong(text: "vẫn qua cổng") }
            return String(format: "%.1f giây, \(used)", took)
        }
        await test("đi thẳng: dò đường mất bao lâu") {
            await begin()
            var out: [String] = []
            for host in ["vnexpress.net", "www.google.com", "github.com", "www.apple.com", "www.mozilla.org"] {
                let start = Date(), road = await tunnel.scout(host)
                guard road == .direct else { throw Wrong(text: "\(host): \(road)") }
                out.append("\(Int(Date().timeIntervalSince(start) * 1000))")
            }
            return out.joined(separator: " · ") + " mili giây"
        }
        await test("đi thẳng: mạng cắt TCP thì vào bằng HTTP/3", seconds: 80) {
            await begin()
            let (took, used, tab) = try await open("https://cloudflare-quic.com/", within: 70)
            defer { tab.sleep() }
            guard used == "h3" else { throw Wrong(text: "vào bằng \(used)") }
            return String(format: "%.1f giây", took)
        }
        await test("đi thẳng: chỉ bật DNS riêng và tách gói, qua cổng hỏng thì quay về đi thẳng", seconds: 100) {
            await begin(Setting(dns: "cloudflare", rescues: false))
            let (took, used, tab) = try await open("https://www.cloudflare.com/robots.txt", within: 90)
            tab.sleep()
            guard used == "h3", tunnel.routes.path("www.cloudflare.com") == .direct else { throw Wrong(text: "\(used), \(tunnel.routes.domains(.direct))") }
            let (again, _, second) = try await open("https://www.cloudflare.com/robots.txt?lan=2", within: 30)
            second.sleep()
            // Sang trang khác thì lại qua cổng như đã chọn.
            let before = tunnel.served
            let (_, _, other) = try await open("https://www.example.com/?lan=\(Int(Date().timeIntervalSince1970))", within: 40)
            other.sleep()
            guard tunnel.leads("www.example.com"), tunnel.served > before else { throw Wrong(text: "trang khác không về cổng") }
            return String(format: "lần đầu %.1f giây, lần hai %.1f giây", took, again)
        }
        await test("đi thẳng: nhớ nhầm là phải qua cổng thì tự sửa", seconds: 100) {
            await begin()
            tunnel.routes.mark("cloudflare-quic.com", .bypass)
            await tunnel.apply()
            guard tunnel.leads("cloudflare-quic.com"), !tunnel.leads("example.com") else { throw Wrong(text: "không cho qua cổng") }
            let (took, used, tab) = try await open("https://cloudflare-quic.com/?lan=3", within: 90)
            tab.sleep()
            guard used == "h3" else { throw Wrong(text: used) }
            return String(format: "%.1f giây", took)
        }
        await test("đi thẳng: có trang khác đang qua cổng thì vẫn dùng được HTTP/3", seconds: 60) {
            await begin()
            tunnel.routes.mark("a.vn", .bypass)
            await tunnel.apply()
            let (took, used, tab) = try await open("https://developers.cloudflare.com/cdn-cgi/trace", within: 50)
            tab.sleep()
            guard used == "h3" else { throw Wrong(text: used) }
            return String(format: "%.1f giây", took)
        }
        await test("đi thẳng: DNS của máy trả địa chỉ sai thì qua cổng", seconds: 80) {
            await begin()
            let (took, used, tab) = try await open("https://www.debian.org/", within: 70)
            tab.sleep()
            guard tunnel.routes.path("www.debian.org") == .bypass, tunnel.leads("www.debian.org"), !tunnel.leads("example.com") else { throw Wrong(text: "không nhớ") }
            let (again, _, second) = try await open("https://www.debian.org/intro/about", within: 30)
            second.sleep()
            return String(format: "lần đầu %.1f giây, lần hai %.1f giây, \(used)", took, again)
        }
        await test("đi thẳng: máy chủ im lặng thì qua cổng", seconds: 80) {
            await begin()
            let (took, used, tab) = try await open("https://www.kernel.org/", within: 70)
            tab.sleep()
            guard tunnel.routes.path("www.kernel.org") == .bypass else { throw Wrong(text: "không nhớ") }
            return String(format: "%.1f giây, \(used)", took)
        }
        await test("đi thẳng: khung con bị chặn thì cho máy chủ của nó qua cổng", seconds: 80) {
            await begin()
            let (_, _, tab) = try await open("https://example.com/?khung=\(Int(Date().timeIntervalSince1970))", within: 40)
            defer { tab.sleep() }
            _ = try? await tab.web?.evaluateJavaScript("var f=document.createElement('iframe');f.src='https://www.debian.org/';document.body.appendChild(f);1")
            let start = Date()
            while tunnel.routes.path("www.debian.org") != .bypass {
                guard Date().timeIntervalSince(start) < 35 else { throw Wrong(text: "35 giây chưa đổi đường") }
                try await Task.sleep(for: .milliseconds(200))
            }
            guard tunnel.leads("www.debian.org"), !tunnel.leads("example.com") else { throw Wrong(text: "đổi nhầm trang") }
            return String(format: "sau %.1f giây", Date().timeIntervalSince(start))
        }
        await test("đi thẳng: máy chủ phụ chỉ vào được bằng HTTP/3", seconds: 80) {
            await begin()
            guard await tunnel.scout("cloudflare-quic.com") == .quic else { throw Wrong(text: "đo sai") }
            guard await tunnel.scout("www.wikipedia.org") == .direct else { throw Wrong(text: "trang tốt mà đòi đổi đường") }
            func plain() async throws -> String {
                guard let url = URL(string: "https://cloudflare-quic.com/cdn-cgi/trace?\(UUID().uuidString)") else { return "" }
                let web = WKWebView(frame: .zero)
                web.load(URLRequest(url: url))
                let start = Date()
                while web.isLoading && Date().timeIntervalSince(start) < 15 { try await Task.sleep(for: .milliseconds(50)) }
                let text = try? await web.evaluateJavaScript("document.body.innerText") as? String
                return (text ?? "").split(separator: "\n").first { $0.hasPrefix("http=") }.map(String.init) ?? "hỏng"
            }
            let before = try await plain()
            guard await QuicHint.give("cloudflare-quic.com") else { throw Wrong(text: "không mở ngầm được") }
            let after = try await plain()
            guard after == "http=http/3" else { throw Wrong(text: "trước: \(before), sau: \(after)") }
            return "trước khi báo: \(before), sau: \(after)"
        }
        await test("đi thẳng: tải phim qua cổng hỏng thì đi thẳng bằng HTTP/3", seconds: 80) {
            await begin()
            guard let url = URL(string: "https://cloudflare-quic.com/") else { return "" }
            func ask() async -> Bool {
                let request = await DownloadNet.request(url, [:])
                return (try? await DownloadNet.session(for: url, [:]).data(for: request)) != nil
            }
            let start = Date()
            var times = 1
            while await !ask() {
                times += 1
                guard Date().timeIntervalSince(start) < 60 else { throw Wrong(text: "\(times) lần vẫn hỏng, \(tunnel.routes.domains(.direct))") }
                try await Task.sleep(for: .seconds(1))
            }
            return String(format: "được ở lần \(times), %.1f giây", Date().timeIntervalSince(start))
        }
        await test("đi thẳng: trang không có thật thì báo lỗi, không thử mãi", seconds: 80) {
            await begin()
            let start = Date()
            do {
                let (_, _, tab) = try await open("https://khong-co-trang-nay-dau.org/", within: 60)
                tab.sleep()
            } catch let error as Wrong where error.text.contains("mã") {
                guard tunnel.routes.path("khong-co-trang-nay-dau.org") == nil else { throw Wrong(text: "vẫn nhớ trang không có") }
                return String(format: "báo lỗi sau %.1f giây", Date().timeIntervalSince(start))
            }
            throw Wrong(text: "vào được trang không có")
        }
        await test("đi thẳng: mỗi loại mạng nhớ riêng") {
            await begin()
            let had = tunnel.routes.network
            defer { tunnel.routes.network = had }
            tunnel.routes.network = "Wi-Fi"
            tunnel.routes.mark("a.vn", .bypass)
            tunnel.routes.mark("phim.a.vn", .direct)
            tunnel.refresh()
            guard tunnel.leads("www.a.vn"), !tunnel.leads("phim.a.vn"), !tunnel.leads("ba.vn") else { throw Wrong(text: "chia đường sai") }
            tunnel.routes.network = "4G/5G"
            tunnel.refresh()
            guard !tunnel.leads("www.a.vn") else { throw Wrong(text: "4G dùng cách của Wi-Fi") }
            tunnel.routes.network = "Wi-Fi"
            tunnel.refresh()
            guard tunnel.leads("www.a.vn") else { throw Wrong(text: "về Wi-Fi thì quên") }
            return "đúng"
        }
        tunnel.change(.init())
        await tunnel.apply()
    }

    private func connectionTests() async {
        typealias Setting = WebTunnel.Setting
        let tunnel = WebTunnel.shared
        var cases: [(String, Setting)] = [
            ("đi thẳng, tắt hết", Setting(cuts: false, rescues: false)),
            ("có sẵn khi mới cài", Setting()),
            ("không tách gói, tự vượt chặn", Setting(cuts: false)),
        ]
        cases += ClientHello.Cut.allCases.map { ("tách \($0.rawValue), DNS của máy", Setting(cut: $0, rescues: false)) }
        cases += SecureDNS.all.map { ("DNS \($0.id), tách gói", Setting(dns: $0.id, rescues: false)) }
        cases += [
            ("DNS adguard, không tách gói", Setting(cuts: false, dns: "adguard", rescues: false)),
            ("DNS adguard, tự vượt chặn, như máy Sơn", Setting(dns: "adguard")),
            ("DNS mullvad không trả lời, tự vượt chặn", Setting(dns: "mullvad")),
            ("DNS adguard chỉ cho trang bị chặn", Setting(dns: "adguard", everywhere: false)),
        ]
        /// Mở một trang bằng kết nối mới tinh; lâu quá 4 giây thì in nhật ký ra để xem kẹt ở đâu.
        func fresh(_ page: String) async throws -> Double {
            tunnel.sweepForTest()
            let had = await NetLog.shared.text().count
            let result: Result<Double, Error>
            do { result = .success(try await self.opens(page, isClean: true)) } catch { result = .failure(error) }
            if case let .success(took) = result, took < 4 { return took }
            await NetLog.shared.text().dropFirst(had).split(whereSeparator: \.isNewline).prefix(30).forEach { self.write("  " + $0) }
            return try result.get()
        }
        for (name, setting) in cases {
            await test("kết nối: \(name)", seconds: 110) {
                tunnel.change(setting)
                tunnel.detours = [:]
                // Tự vượt chặn thì trang nào cũng đi thẳng; ở đây muốn thử chính đường qua cổng.
                if setting.rescues { ["google.com", "example.com", "vnexpress.net", "wikipedia.org"].forEach { tunnel.routes.mark($0, .bypass) } }
                await tunnel.apply()
                let before = tunnel.served
                let had = await NetLog.shared.text().count
                var times: [String] = []
                var problems: [String] = []
                // Máy GitHub không nối tới được Mullvad: không bật tự vượt chặn thì hỏi một trang là đủ biết.
                for page in ["https://www.google.com/", "https://example.com/", "https://vnexpress.net/", "https://www.wikipedia.org/"].prefix(setting.dns.hasPrefix("mullvad") && !setting.rescues ? 1 : 4) {
                    do { times.append(String(format: "%.1f", try await fresh(page))) } catch { problems.append((error as? Wrong)?.text ?? "\(error)") }
                }
                guard problems.isEmpty else { throw Wrong(text: problems.joined(separator: "; ")) }
                guard (tunnel.served >= before + 4) == setting.isOn else { throw Wrong(text: "đi sai đường: cổng nhận \(tunnel.served - before)") }
                if setting.isOn {
                    // Nhật ký phải có đủ bốn trang, hỏi đúng DNS đã chọn.
                    let way = SecureDNS.named(setting.dns).flatMap { setting.everywhere && !$0.id.hasPrefix("mullvad") ? $0.name : nil } ?? "DNS của máy"
                    let lines = await NetLog.shared.text().dropFirst(had).split(whereSeparator: \.isNewline)
                    let missing = ["www.google.com", "example.com", "vnexpress.net", "www.wikipedia.org"].filter { host in
                        !lines.contains { $0.contains(" \(host) \(way) ") || (setting.dns.hasPrefix("mullvad") && $0.contains(" \(host) AdGuard ")) }
                    }
                    if !missing.isEmpty { lines.suffix(25).forEach { self.write("  " + $0) } }
                    guard missing.isEmpty else { throw Wrong(text: "không thấy \(missing.joined(separator: ", ")) đi qua \(way)") }
                }
                return "4 trang, " + times.joined(separator: " · ") + " giây, " + (setting.isOn ? "qua cổng \(tunnel.served - before) kết nối" : "đi thẳng")
            }
        }
        // Đổi qua lại nhiều lần, có lúc giữ kết nối cũ như người dùng thật: chỗ hay kẹt nhất.
        for keeps in [true, false] {
            await test("kết nối: đổi cài đặt liên tục 30 lượt, \(keeps ? "giữ" : "bỏ") kết nối cũ", seconds: 300) {
                var worst = 0.0, slow = 0
                for turn in 0..<30 {
                    tunnel.change([Setting(dns: "adguard"), Setting(cuts: false, rescues: false), Setting(dns: "google"), Setting(), Setting(dns: "cloudflare", rescues: false)][turn % 5])
                    await tunnel.apply()
                    if !keeps { tunnel.sweepForTest() }
                    let had = await NetLog.shared.text().count
                    let start = Date()
                    do { _ = try await self.opens(turn % 3 == 0 ? "https://example.com/" : "https://www.google.com/") } catch { self.write("  lượt \(turn + 1): \((error as? Wrong)?.text ?? "\(error)")") }
                    let took = Date().timeIntervalSince(start)
                    worst = max(worst, took)
                    if took > 4 {
                        slow += 1
                        self.write("  lượt \(turn + 1) mất \(Int(took)) giây:")
                        await NetLog.shared.text().dropFirst(had).split(whereSeparator: \.isNewline).prefix(20).forEach { self.write("  " + $0) }
                    }
                    if turn % 7 == 6 { try await Task.sleep(for: .seconds(2)) }
                }
                guard slow == 0 else { throw Wrong(text: "\(slow) lượt chậm hoặc hỏng, lâu nhất \(Int(worst)) giây") }
                return String(format: "lượt lâu nhất %.1f giây", worst)
            }
        }
        tunnel.change(.init())
        await tunnel.apply()
    }

    // MARK: - Cài đặt (HANDOFF 35, 36)

    private func settingsTests() async {
        let store = UserDefaults.standard
        await test("cài đặt: giá trị có sẵn và giá trị lạ") {
            for key in [Options.connections, Options.parallel, Options.buffer, Options.webAhead, Options.asksWeb, Options.duck, Options.groqModel, Options.looksUp] { store.removeObject(forKey: key) }
            guard Options.fileConnections == 6, Options.filesAtOnce == 2, Options.bufferTime == 3_000, Options.hearsWebAhead, Options.asksBeforeWebDownload,
                  !Options.searchesDuck, Options.looksUpMovies, GroqClient.model == "openai/gpt-oss-120b" else { throw Wrong(text: "giá trị có sẵn bị đổi") }
            store.set(99, forKey: Options.connections)
            store.set(7, forKey: Options.buffer)
            store.set("mô hình cũ", forKey: Options.groqModel)
            defer { [Options.connections, Options.buffer, Options.groqModel].forEach { store.removeObject(forKey: $0) } }
            guard Options.fileConnections == 6, Options.bufferTime == 60_000, GroqClient.model == "openai/gpt-oss-120b" else { throw Wrong(text: "nhận giá trị lạ") }
            return "như bản cũ"
        }
        await test("cài đặt: tên miền gõ vào") {
            for (typed, host) in [("https://www.JavBus.com/en/", "www.javbus.com"), (" busfan.example ", "busfan.example"), ("javbus", nil), ("a b.com", nil), ("", nil), ("https://1.2.3.4", nil)] as [(String, String?)] {
                guard Options.host(typed) == host else { throw Wrong(text: "\(typed) → \(Options.host(typed) ?? "không")") }
            }
            return "đúng cả 6"
        }
        await test("cài đặt: hỏi bản mới", seconds: 30) {
            guard AppInfo.release(Data(#"{"tag_name":"ban-13","body":"x","html_url":"https://la.example"}"#.utf8))?.page.host == "github.com",
                  AppInfo.release(Data(#"{"tag_name":"thu-1"}"#.utf8)) == nil else { throw Wrong(text: "đọc sai câu trả lời") }
            let latest = try await AppInfo.latest()
            guard latest.number >= 12, !latest.notes.isEmpty else { throw Wrong(text: "Bản \(latest.number)") }
            return "GitHub trả lời Bản \(latest.number)"
        }
        await test("cài đặt: tìm bằng DuckDuckGo", seconds: 30) {
            store.set(true, forKey: Options.duck)
            defer { store.removeObject(forKey: Options.duck) }
            guard WebAddress.url(from: "phim hay")?.host == "duckduckgo.com" else { throw Wrong(text: "vẫn tìm ở \(WebAddress.url(from: "phim hay")?.host ?? "?")") }
            let words = await WebAddress.suggestions("iphone")
            guard words.count > 2 else { throw Wrong(text: "gợi ý: \(words)") }
            return "\(words.count) gợi ý"
        }
        await test("cài đặt: phim không tìm thấy", seconds: 90) {
            let movies = MovieLibrary.shared
            guard try await movies.load("QZXW-99871", film: "QZXW-99871.mp4") == nil else { throw Wrong(text: "mã bịa mà vẫn có") }
            guard movies.missing["QZXW-99871"]?.film == "QZXW-99871.mp4" else { throw Wrong(text: "không ghi lại") }
            let saved = try JSONDecoder().decode([String: MovieLibrary.Missing].self, from: Data(contentsOf: MovieLibrary.home.appending(path: "khong-co.list")))
            movies.forgetMissing("QZXW-99871")
            guard saved["QZXW-99871"] != nil, movies.missing["QZXW-99871"] == nil else { throw Wrong(text: "không giữ trên máy hoặc không bỏ được") }
            return "ghi được, bỏ được"
        }
        await test("cài đặt: danh sách DNS AdGuard", seconds: 280) {
            let blocker = AdBlocker()
            let old = blocker.picked
            AdBlocker.sources.forEach { blocker.setPicked($0.id == "adguard-dns", $0.id) }
            let start = Date()
            await blocker.update()
            AdBlocker.sources.forEach { blocker.setPicked(old.contains($0.id), $0.id) }
            store.removeObject(forKey: "adblock.updated") // bài chặn quảng cáo sau đó phải tải lại bộ thường
            guard blocker.count > 10_000 else { throw Wrong(text: "\(blocker.count) quy tắc, \(blocker.error ?? "")") }
            return "\(blocker.count) quy tắc, WebKit từ chối \(blocker.refused), \(Int(Date().timeIntervalSince(start))) giây"
        }
    }

    /// Ghi lại lỗi của WebKit, thứ mà trang tự nó không nói ra.
    private final class PageWatch: NSObject, WKNavigationDelegate {
        var text = ""
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { text += " bắt đầu" }
        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) { text += " hiện" }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { text += " xong" }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            text += " hỏng \((error as NSError).domain) \((error as NSError).code)"
        }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { text += " iOS tắt trang" }
    }

    private func browser() async throws -> String {
        await WebTunnel.shared.apply()
        let before = WebTunnel.shared.served
        let config = WKWebViewConfiguration()
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 300, height: 300), configuration: config)
        let watch = PageWatch()
        web.navigationDelegate = watch
        guard let url = URL(string: "https://www.example.com/") else { return "" }
        let start = Date()
        // Bài khác vừa mở trang này thì WebKit lấy từ bộ nhớ, không gọi mạng, trông như không qua cổng.
        web.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData))
        while web.title?.isEmpty != false {
            try await Task.sleep(for: .milliseconds(200))
            if watch.text.contains("hỏng") || Date().timeIntervalSince(start) > 50 {
                await NetLog.shared.text().split(whereSeparator: \.isNewline).suffix(25).forEach { self.write("  " + $0) }
                throw Wrong(text: "WebKit:\(watch.text); cổng nhận thêm \(WebTunnel.shared.served - before); sau \(Int(Date().timeIntervalSince(start))) giây")
            }
        }
        guard WebTunnel.shared.served > before else { throw Wrong(text: "trang mở được nhưng không đi qua proxy") }
        return String(format: "%@ sau %.1f giây", web.title ?? "", Date().timeIntervalSince(start))
    }

    // MARK: - Chỉnh phụ đề, tập kế, tên riêng

    /// Thư mục "thu" trong máy: hai tập 30 giây có phụ đề nằm trong phim, tập 1 có thêm file rời.
    private func twoFilms() async throws -> (Catalog, [LibraryEntry]) {
        guard let url = URL(string: "http://127.0.0.1:8090/phu-de.mkv") else { throw Wrong(text: "link hỏng") }
        let film = try await URLSession.shared.data(from: url).0
        let folder = LocalFiles.url("thu")
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in ["Phim 01.mkv", "Phim 02.mkv"] { try film.write(to: folder.appending(path: name)) }
        try Data("1\n00:00:03,000 --> 00:00:05,000\nChào Lý Tiêu Dao\n\n2\n00:00:08,000 --> 00:00:10,000\nTạm biệt\n".utf8).write(to: folder.appending(path: "Phim 01.srt"))
        let catalog = Catalog(pikpak: PikPakModel(), nas: NasModel())
        let list = try await catalog.list(.local(path: "thu"))
        guard list.filter(\.isVideo).count == 2 else { throw Wrong(text: "thư mục có \(list.map(\.name))") }
        return (catalog, list)
    }

    private func subtitleOffset() async throws -> String {
        let (catalog, list) = try await twoFilms()
        guard let film = list.first(where: { $0.name == "Phim 01.mkv" })?.playItem else { throw Wrong(text: "thiếu tập 1") }
        func open() async throws -> SubtitleModel {
            let model = SubtitleModel(catalog: catalog, translators: Translators())
            model.open(for: film, folder: list)
            while model.isLoading || model.selected == nil { try await Task.sleep(for: .milliseconds(50)) }
            return model
        }
        func seen(_ model: SubtitleModel, _ time: Int64) -> String { model.show(at: time); return model.original }
        let first = try await open()
        first.offset = 0
        guard seen(first, 3500).hasPrefix("Chào"), seen(first, 6000).isEmpty else { throw Wrong(text: "chưa chỉnh đã sai") }
        first.offset += 2000
        guard seen(first, 3500).isEmpty, seen(first, 5500).hasPrefix("Chào") else { throw Wrong(text: "muộn 2 giây không đúng") }
        first.offset = -1500
        guard first.original.isEmpty, seen(first, 2000).hasPrefix("Chào"), seen(first, 4000).isEmpty, seen(first, 7000) == "Tạm biệt" else { throw Wrong(text: "sớm 1,5 giây không đúng") }
        first.close()
        guard first.offset == 0 else { throw Wrong(text: "đóng phim mà còn giữ độ lệch") }
        let again = try await open()
        guard again.offset == -1500 else { throw Wrong(text: "mở lại quên độ lệch: \(again.offset)") }
        again.select(nil)
        guard again.offset == 0 else { throw Wrong(text: "phụ đề khác mà dùng chung độ lệch") }
        again.select(again.choices.first?.id)
        while again.isLoading { try await Task.sleep(for: .milliseconds(50)) }
        again.offset = 0
        again.close()
        return "muộn, sớm đều đúng, nhớ riêng từng phụ đề; ghi là “\(SubtitleOffset.words(-1500))”"
    }

    /// Mở một tập trong cửa sổ thật, phát tới khi chạy.
    private func watch(_ name: String, _ catalog: Catalog, _ list: [LibraryEntry]) async throws -> PlayerModel {
        guard let film = list.first(where: { $0.name == name })?.playItem else { throw Wrong(text: "thiếu " + name) }
        let model = PlayerModel(item: film, folder: list, history: WatchHistory(), catalog: catalog,
                                subtitles: SubtitleModel(catalog: catalog, translators: Translators()))
        model.surface.frame = CGRect(x: 0, y: 60, width: 384, height: 216)
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }.first?.addSubview(model.surface)
        model.begin()
        try await playing(model)
        return model
    }

    private func playing(_ model: PlayerModel) async throws {
        while !model.isStarted || model.isLoading {
            if let error = model.error { throw Wrong(text: error) }
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    /// Chữ sáng nằm từ hàng nào tới hàng nào trên hình đen 640×360.
    private func textRows(_ model: PlayerModel, _ name: String) async throws -> ClosedRange<Int> {
        let file = URL.temporaryDirectory.appending(path: name + ".png")
        var seen = ""
        for turn in 0..<16 {
            try? FileManager.default.removeItem(at: file)
            model.snapshot(file)
            try await Task.sleep(for: .milliseconds(700))
            // VLC không chụp được thì chụp chính khung hình trên màn.
            let view = model.surface
            let shot = turn % 2 == 0 ? UIImage(contentsOfFile: file.path)?.cgImage
                : UIGraphicsImageRenderer(bounds: view.bounds).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }.cgImage
            guard let image = shot else { continue }
            var dots = [UInt8](repeating: 0, count: 640 * 360)
            guard let c = CGContext(data: &dots, width: 640, height: 360, bitsPerComponent: 8, bytesPerRow: 640, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { break }
            c.draw(image, in: CGRect(x: 0, y: 0, width: 640, height: 360))
            let rows = (0..<360).filter { y in dots[(y * 640)..<((y + 1) * 640)].contains { $0 > 128 } }
            guard let top = rows.first, let low = rows.last else {
                seen += " | " + (turn % 2 == 0 ? "VLC" : "màn") + " \(image.width)×\(image.height), sáng nhất \(dots.max() ?? 0), rãnh \(model.insideTrack), phim ở \(model.position)"
                continue
            }
            if let small = UIImage(cgImage: image).jpegData(compressionQuality: 0.6) { write("ANH \(name) \(small.base64EncodedString())") }
            return top...low
        }
        throw Wrong(text: "không thấy chữ trên hình (\(name)): \(seen)")
    }

    /// Máy có Haas-ja 1.0 (file giả đúng cỡ) thì phải báo bản 1.5, tải xong mới bỏ bản cũ. Danh sách chung: bản lạ thì báo cần app mới.
    private func updatesModel() async throws -> String {
        let model = SpeechModel.haas, files = FileManager.default, models = SpeechModels.shared
        models.remove(model)
        try files.createDirectory(at: model.folder, withIntermediateDirectories: true)
        for part in model.own[1].parts {
            let file = model.folder.appending(path: part.local)
            files.createFile(atPath: file.path, contents: nil)
            let handle = try FileHandle(forWritingTo: file)
            try handle.truncate(atOffset: UInt64(part.size))
            try handle.close()
        }
        models.refresh()
        guard models.isReady(model), models.editions[model]?.name == "v1.0", models.update(model)?.name == "v1.5", ModelNews.waiting == "Haas-ja v1.5" else {
            throw Wrong(text: "không báo bản mới: \(ModelNews.waiting)")
        }
        // Danh sách giả: v1.6 cùng kiểu, bản khác kiểu, bản sai mã băm, tên file đòi ra ngoài thư mục.
        func pack(_ n: Int, _ parts: [SpeechModel.Part], _ bend: (Int, [String: Any]) -> [String: Any] = { $1 }) -> [String: Any] {
            ["n": n, "name": "v1.6", "app": 58, "note": "thử", "parts": parts.enumerated().map { bend($0, ["asset": $1.asset, "local": $1.local, "size": $1.size, "sha256": $1.sha, "gz": $1.packed > 0, "transfer": max($1.packed, $1.size)]) }]
        }
        func answer(_ map: [String: Any]) throws -> ModelNews.Answer {
            let text = String(decoding: try JSONSerialization.data(withJSONObject: ["v": 1, "packs": ["haas": map]]), as: UTF8.self)
            return ModelNews.parse(text)["haas"] ?? .nothing
        }
        let now = model.own[0].parts
        guard case let .edition(same) = try answer(pack(3, now)), same.n == 3, same.folder == "v1.6", same.parts.count == now.count else { throw Wrong(text: "không nhận bản cùng kiểu") }
        guard case .needsApp("v1.6") = try answer(pack(3, Array(now.dropLast()))) else { throw Wrong(text: "bản khác kiểu mà không báo cần app mới") }
        guard case .nothing = try answer(pack(3, now) { i, one in i == 1 ? one.merging(["sha256": "zz"]) { $1 } : one }) else { throw Wrong(text: "nhận mã băm sai") }
        guard case .nothing = try answer(pack(3, now) { i, one in i == 1 ? one.merging(["asset": "../x"]) { $1 } : one }) else { throw Wrong(text: "nhận tên file lạ") }
        guard case .edition = ModelNews.parse(#"{"v":1,"packs":{}}"#)["haas"] ?? .nothing else { return try await finish() }
        throw Wrong(text: "danh sách trống mà vẫn có bản mới")

        func finish() async throws -> String {
            _ = await ModelNews.check(now: true)
            let list = UserDefaults.standard.string(forKey: ModelNews.key) ?? ""
            guard list.contains("packs") else { throw Wrong(text: "không đọc được danh sách chung") }
            models.download(model)
            var usable = true
            while models.update(model) != nil {
                usable = usable && models.isReady(model)
                if case let .failed(why) = models.state(model) { throw Wrong(text: why) }
                try await Task.sleep(for: .milliseconds(300))
            }
            let left = try files.contentsOfDirectory(atPath: model.folder.path)
            guard usable, models.editions[model]?.name == "v1.5", left == ["v1.5"] else { throw Wrong(text: "sau khi tải: \(left)") }
            guard ModelNews.askedAt.map({ Date().timeIntervalSince($0) < 900 }) == true else { throw Wrong(text: "không ghi giờ đã hỏi") }
            return "bản tiếng Việt sẽ tải: \(SpeechModel.vietnamese.newest.name.isEmpty ? "có sẵn trong app" : SpeechModel.vietnamese.newest.name); báo v1.5, tải \(PikPakFile.sizeText(model.transfer)), bỏ bản cũ"
        }
    }

    /// Giả lập không có bộ nghe của Apple: ở đây chỉ kiểm được cách ghép dòng, và lúc không chạy được thì báo rõ chứ không treo.
    private func appleEar() async throws -> String {
        func piece(_ text: String, _ start: Int64, _ end: Int64) -> AppleSpeech.Piece { .init(text: text, start: start, end: end) }
        func read(_ parts: [[AppleSpeech.Piece]]) -> [Cue] {
            var joiner = AppleSpeech.Joiner(language: "ja")
            var out: [Cue] = []
            for part in parts { out += joiner.add(part) }
            return out + joiner.flush()
        }
        func check(_ lines: [Cue], _ want: [String], _ what: String) throws {
            guard lines.map(\.text) == want else { throw Wrong(text: what + ": " + lines.map { "\($0.start)-\($0.end) \($0.text)" }.joined(separator: " | ")) }
        }
        let lines = read([[piece("今日は", 1000, 1500), piece("いい天気", 1500, 2300), piece("ですね。", 2300, 2900), piece("映画を", 3000, 3500),
                           piece("見に行きましょう", 3500, 4600), piece("ああ", 7000, 7300), piece("週末は", 9000, 9500), piece("暇ですか？", 9500, 10_300)]])
        try check(lines, ["今日はいい天気ですね。", "映画を見に行きましょう", "週末は暇ですか？"], "ghép dòng sai")
        guard lines[1].start == 3000, lines[2].end == 10_300 else { throw Wrong(text: "ghép dòng sai giờ") }
        // Khúc trước kết thúc giữa từ của khúc sau, hoặc nghỉ hơi giữa từ: từ phải còn nguyên.
        try check(read([[piece("実は先", 0, 900)], [piece("月", 900, 1100), piece("五周年を迎えました。", 1100, 3000)]]), ["実は先月五周年を迎えました。"], "khúc cắt giữa từ")
        try check(read([[piece("これは", 0, 600), piece("ヤバ", 600, 1000), piece("ー", 2100, 2300), piece("イですね。", 2300, 3000)]]), ["これはヤバーイですね。"], "nghỉ hơi giữa từ")
        // Nói liền một mạch dài: có cắt, không mất chữ, không cắt trước chữ nhỏ.
        let long = "私が仕事を始めた時は周りに年上の人しかいなかったので毎日とても緊張していましたけど今はもう慣れました"
        let run = long.enumerated().map { piece(String($1), Int64($0) * 150, Int64($0) * 150 + 150) }
        let parts = read([run])
        guard parts.count >= 2, parts.map(\.text).joined() == long, parts.allSatisfy({ $0.text.count <= 40 && !"ゃっょゅーかった".prefix(5).contains($0.text.first ?? " ") }) else {
            throw Wrong(text: "câu dài cắt sai: " + parts.map(\.text).joined(separator: " | "))
        }
        let order = AppleSpeech.order(["th", "ko", "fr", "ja", "vi", "ko"])
        guard Array(order.prefix(3)) == ["ja", "ko", "vi"], order.count == 5, AppleSpeech.code(Locale(identifier: "zh-HK")) == "yue", AppleSpeech.code(Locale(identifier: "zh_CN")) == "zh",
              AppleSpeech.code(Locale(identifier: "vi-VN")) == "vi" else { throw Wrong(text: "xếp tiếng sai: \(order)") }
        guard AppleSpeech.isOn else { return "ghép dòng đúng; máy này dưới iOS 26" }
        guard let url = URL(string: "http://127.0.0.1:8090/ja.m4a") else { return "" }
        guard ((try await URLSession.shared.data(from: url).1) as? HTTPURLResponse)?.statusCode == 200 else { return "ghép dòng đúng; máy này không có giọng để thử" }
        let length = Int64(try await AVURLAsset(url: url).load(.duration).seconds * 1000)
        let film = HeardFilm(.appleVi, film: "thu-\(UUID())", track: nil, language: "ja") { HeardFilm.Sound(link: PlayLink(url: url)) }
        defer { film.close() }
        let began = Date()
        while film.problem == nil, !film.isFinished || film.isReading, Date().timeIntervalSince(began) < 260 {
            film.follow(0, of: length)
            try await Task.sleep(for: .milliseconds(200))
        }
        var answer = ""
        do { answer = "dịch được: " + (try await AppleTranslate.shared.translate(["Good morning"], from: "en")[0] ?? "") } catch { answer = "dịch: " + (errorText(error) ?? "\(error)") }
        let heard = film.lines.map { "\($0.start)-\($0.end) \($0.text)" }.joined(separator: " | ")
        guard film.problem != nil || film.isFinished else { throw Wrong(text: "chờ mãi không có chữ, không báo lỗi: \(heard); " + AppleTrace.shared.text()) }
        return "ghép dòng đúng, câu dài thành: \(parts.map(\.text).joined(separator: " / ")); \(film.problem ?? "nghe được: " + heard); \(answer) | " + AppleTrace.shared.text().replacingOccurrences(of: "\n", with: " · ")
    }

    /// Màn hình khoá có đúng tên, giờ; bấm từ đó thì phim nghe theo; lặp đoạn thì quay về đầu đoạn.
    private func lockScreenAndLoop() async throws -> String {
        let (catalog, list) = try await twoFilms()
        let model = try await watch("Phim 01.mkv", catalog, list)
        defer { model.close(); model.surface.removeFromSuperview() }
        func info(_ key: String) -> Any? { MPNowPlayingInfoCenter.default().nowPlayingInfo?[key] }
        while model.duration == 0 || info(MPNowPlayingInfoPropertyPlaybackRate) as? Double != 1 { try await Task.sleep(for: .milliseconds(100)) }
        let title = info(MPMediaItemPropertyTitle) as? String ?? ""
        guard title == "Phim 01.mkv", let length = info(MPMediaItemPropertyPlaybackDuration) as? Double, abs(length * 1000 - Double(model.duration)) < 2 else {
            throw Wrong(text: "màn hình khoá ghi “\(title)”")
        }
        model.remote(play: false)
        try await Task.sleep(for: .milliseconds(400))
        guard !model.isPlaying, info(MPNowPlayingInfoPropertyPlaybackRate) as? Double == 0 else { throw Wrong(text: "bấm dừng từ màn hình khoá mà phim còn chạy") }
        model.remote(seek: 5000)
        model.remote(play: nil)
        try await Task.sleep(for: .seconds(2))
        guard model.isPlaying, model.position > 4500, let at = info(MPNowPlayingInfoPropertyElapsedPlaybackTime) as? Double, at > 4 else { throw Wrong(text: "tua hoặc phát từ màn hình khoá không ăn, đang ở \(model.position)") }
        // Cùng thao tác lúc khoá máy rồi mở lại: tắt hình, phát tiếng, trả hình.
        model.startLoop()
        let from = model.loop?.from ?? 0
        model.setLoopEnd()
        guard model.loop?.to == nil else { throw Wrong(text: "nhận đoạn ngắn dưới 1 giây") }
        while model.position < from + 3000 { try await Task.sleep(for: .milliseconds(50)) }
        model.setLoopEnd()
        guard let to = model.loop?.to else { throw Wrong(text: "không đặt được cuối đoạn") }
        var turns = 0, last = model.position, top: Int64 = 0
        let until = Date().addingTimeInterval(14)
        while Date() < until {
            try await Task.sleep(for: .milliseconds(50))
            if model.position < last - 1000 { turns += 1 }
            last = model.position
            top = max(top, last)
        }
        guard turns >= 2, top < to + 1500 else { throw Wrong(text: "quay về \(turns) lần, chạy lố tới \(top), cuối đoạn \(to)") }
        model.stopLoop()
        while model.position < to + 1500 { try await Task.sleep(for: .milliseconds(50)) }
        return "tên, giờ, dừng, phát, tua đúng; lặp \(turns) lần trong 14 giây, lố nhất \(max(0, top - to)) ms; thôi lặp thì chạy qua"
    }

    private func insideSubtitle() async throws -> String {
        let style = SubtitleStyle.shared
        style.reset()
        let (catalog, list) = try await twoFilms()
        let model = try await watch("Phim 02.mkv", catalog, list)
        defer { model.close(); model.surface.removeFromSuperview(); style.reset() }
        while model.subtitleTracks.filter({ $0.id != -1 }).isEmpty { try await Task.sleep(for: .milliseconds(100)) }
        guard let track = model.subtitleTracks.first(where: { $0.id != -1 }) else { throw Wrong(text: "không có rãnh") }
        model.selectSubtitle(track.id)
        let usual = try await textRows(model, "phu-de-thuong")
        model.subtitles.offset = 1500
        try await Task.sleep(for: .seconds(1.5))
        guard model.insideDelay == 1_500_000 else { throw Wrong(text: "VLC nhận độ lệch \(model.insideDelay)") }
        model.subtitles.offset = 0
        style.size = 2
        style.height = 0.4
        let before = style.settled
        while style.settled == before { try await Task.sleep(for: .milliseconds(100)) }
        let place = model.position
        model.restyleInside() // trong app thì màn trình phát gọi
        try await playing(model)
        let back = model.position
        guard abs(back - place) < 5000 else { throw Wrong(text: "mở lại nhảy từ \(place) sang \(back)") }
        while model.insideTrack != track.id { try await Task.sleep(for: .milliseconds(100)) }
        let big = try await textRows(model, "phu-de-to-cao")
        // Nhấc 40% của 360 hàng là 144 hàng.
        guard big.count > usual.count * 3 / 2, (115...175).contains(usual.upperBound - big.upperBound) else { throw Wrong(text: "thường \(usual), to và cao \(big)") }
        return "độ lệch vào VLC, chữ từ hàng \(usual) thành \(big), vẫn đúng rãnh và đúng chỗ"
    }

    private func goesToNext() async throws -> String {
        let (catalog, list) = try await twoFilms()
        /// Tua gần hết rồi chờ hết phim; trả về false khi trình phát tự đóng.
        func toEnd(_ model: PlayerModel) async throws -> Bool {
            var closed = false
            model.onClose = { closed = true }
            while model.duration <= 0 { try await Task.sleep(for: .milliseconds(100)) }
            model.seek(to: 28_000)
            while model.upNext == nil && !closed { try await Task.sleep(for: .milliseconds(100)) }
            return !closed
        }
        let first = try await watch("Phim 01.mkv", catalog, list)
        guard try await toEnd(first), first.upNext?.item.name == "Phim 02.mkv" else { throw Wrong(text: "không đếm sang tập 2") }
        first.cancelNext()
        try await Task.sleep(for: .seconds(2.5))
        guard first.upNext != nil, first.upNext?.left == nil, first.item.name == "Phim 01.mkv" else { throw Wrong(text: "bấm Huỷ mà vẫn chạy") }
        first.close()
        first.surface.removeFromSuperview()

        let model = try await watch("Phim 01.mkv", catalog, list)
        defer { model.close(); model.surface.removeFromSuperview() }
        guard try await toEnd(model) else { throw Wrong(text: "đóng luôn, không đếm") }
        let start = Date()
        while model.item.name == "Phim 01.mkv" { try await Task.sleep(for: .milliseconds(100)) }
        let took = Date().timeIntervalSince(start)
        guard abs(took - 10) < 2 else { throw Wrong(text: "chờ \(took) giây mới sang") }
        try await playing(model)
        guard try await !toEnd(model) else { throw Wrong(text: "tập cuối mà không đóng") }
        return "Huỷ thì đứng lại, để yên thì sang sau \(String(format: "%.1f", took)) giây, tập cuối thì đóng"
    }

    private func fixedNames() async throws -> String {
        let one = PlayItem(source: .local, fileId: "thu/1.mkv", folderId: "thu", name: "1"), two = PlayItem(source: .local, fileId: "thu/2.mkv", folderId: "thu", name: "2")
        let other = PlayItem(source: .local, fileId: "khac/1.mkv", folderId: "khac", name: "1")
        let names = [FixedName(original: "李逍遥", vietnamese: "Lý Tiêu Dao"), FixedName(original: "Moon \"Gate\"", vietnamese: "Cổng Trăng")]
        try NameList.save(names, NameList.key(one))
        defer { try? NameList.save([], NameList.key(one)) }
        guard NameList.load(NameList.key(two)) == names, NameList.load(NameList.key(other)).isEmpty else { throw Wrong(text: "không theo thư mục") }
        let order = TranslateFormat.system(source: "zh", heard: false, fixed: names)
        guard order.contains(#""李逍遥":"Lý Tiêu Dao""#), order.contains(#"Moon \"Gate\""#), order.contains("Return a JSON array"),
              !TranslateFormat.system(source: "zh", heard: false).contains("has fixed how") else { throw Wrong(text: order) }
        let many = (0..<60).map { FixedName(original: "tên\($0)x", vietnamese: "\($0)") }
        guard NameList.needed(many, in: ["có TÊN7x ở đây"]).map(\.vietnamese) == ["7"], NameList.needed(names, in: [""]).count == 2 else { throw Wrong(text: "lọc tên sai") }
        // Sửa bảng tên trong lúc xem: bảng cất cho cả thư mục.
        let (catalog, list) = try await twoFilms()
        guard let film = list.first(where: { $0.name == "Phim 01.mkv" })?.playItem, let next = list.first(where: { $0.name == "Phim 02.mkv" })?.playItem else { throw Wrong(text: "thiếu phim") }
        let model = SubtitleModel(catalog: catalog, translators: Translators())
        model.open(for: film, folder: list)
        while model.isLoading { try await Task.sleep(for: .milliseconds(50)) }
        model.show(at: 3500)
        guard model.lastSeen.original == "Chào Lý Tiêu Dao" else { throw Wrong(text: "không giữ câu vừa xem") }
        try model.setNames([names[0]])
        model.open(for: next, folder: list)
        guard model.names == [names[0]] else { throw Wrong(text: "tập sau không thấy bảng tên") }
        try model.setNames([])
        model.close()
        return "mọi tập cùng thư mục dùng chung, vào đúng lời dặn bộ dịch"
    }

    // MARK: - Chặn quảng cáo

    /// Trang mẫu: thứ phải giữ và thứ phải ẩn nằm cạnh nhau. Khung nhúng ở 127.0.0.1 là "máy chủ khác" so với localhost.
    private func adServer() async throws -> Int {
        let port = Held(0)
        let server = LocalServer { path in
            func html(_ s: String) -> LocalServer.Answer { LocalServer.Answer(type: "text/html; charset=utf-8", body: Data(s.utf8)) }
            let other = "http://127.0.0.1:\(port.value)"
            if path.hasPrefix("/anh/") {
                return LocalServer.Answer(type: "image/svg+xml", body: Data(#"<svg xmlns="http://www.w3.org/2000/svg" width="300" height="300"><rect width="300" height="300" fill="steelblue"/></svg>"#.utf8))
            }
            switch path.split(separator: "?").first.map(String.init) ?? path {
            case "/xem": return html(#"""
            <!doctype html><meta name=viewport content="width=device-width,initial-scale=1"><title>Thử</title>
            <style>body{margin:0;font:16px sans-serif}img{display:block}</style>
            <script>window.maxAds=5;window.thu=1</script>
            <script>window.moKhung=1;document.addEventListener('click',function(){var popunder=1});window.moKhung=2</script>
            <script>window.lanh=1;document.addEventListener('click',function(){});window.lanh=2</script>
            <script>window.xoaToi=1</script>
            <script>window.dungLai=1;try{popUpThu;window.dungLai=2}catch(e){}</script>
            <script src="/quangcao-thu.js"></script>
            <header id=dau style="position:sticky;top:0;background:#fff"><a href="/"><img class=banner src="/anh/logo-banner.png" width=200 height=50></a><button aria-label=close>☰</button></header>
            <nav id=menu class=ads-top><a href="/a">Phim lẻ</a></nav>
            <div id=tai class=downloads-top>Tải nhiều</div>
            <div id=trang class="page has-banner-ads"><h1>Phim hoạt hình</h1>
            <a href="/phim/a"><img id=bia src="/anh/a.jpg" width=180 height=260></a>
            <a href="/phim/b"><img id=ngang src="/anh/b.jpg" width=380 height=120></a>
            <iframe id=phim src="KHAC/embed/phim" width=360 height=202 allowfullscreen></iframe>
            <a href="https://nhacai.example/?aff=1"><img id=nhacai src="/anh/9bet.gif" width=380 height=90></a>
            <iframe id=khung src="KHAC/slot" width=300 height=250></iframe>
            <iframe id=trong width=300 height=100></iframe>
            <div id=chu class=luat>Quảng cáo</div><div id=chu2 class=luat>Diễn viên</div>
            <div id=popup class=popup-ads>Nổ hũ</div></div>
            <div id=day style="position:fixed;left:0;right:0;bottom:0"><a href="https://khac.example/x"><img src="/anh/c.jpg" width=390 height=60></a></div>
            <div style="height:900px"></div>
            <script>
            window.mo=window.open('https://qc.example/');
            var t=document.getElementById('trong').contentDocument;t.open();t.write('<a href="https://khac.example/y"><img src="/anh/d.jpg" width=300 height=100></a>');t.close();
            addEventListener('message',function(e){if(e.data&&e.data.khung)window.tuKhung=e.data});
            function thay(id){var e=document.getElementById(id);return !!e&&e.getClientRects().length>0}
            function ketQua(){var o={maxAds:window.maxAds,moKhung:window.moKhung,lanh:window.lanh,xoaToi:window.xoaToi===undefined,dungLai:window.dungLai,mo:window.mo===null,taiQC:!!window.quangCaoDaTai,tuKhung:window.tuKhung||null,thay:[]};
            ['dau','menu','tai','trang','bia','ngang','phim','nhacai','khung','trong','chu','chu2','popup','day'].forEach(function(i){if(thay(i))o.thay.push(i)});return JSON.stringify(o)}
            </script>
            """#.replacingOccurrences(of: "KHAC", with: other))
            case "/quangcao-thu.js": return LocalServer.Answer(type: "text/javascript", body: Data("window.quangCaoDaTai=1".utf8))
            case "/embed/phim": return html(#"""
            <body style="margin:0"><div class=trong-khung id=q>Quảng cáo trong khung</div><p id=p>Phim</p>
            <script>window.maxAds=5;setInterval(function(){parent.postMessage({khung:1,qc:document.getElementById('q').getClientRects().length,phim:document.getElementById('p').getClientRects().length,maxAds:window.maxAds},'*')},300)</script>
            """#)
            case "/slot": return html("<p>quảng cáo</p>")
            case "/kin": return html(#"""
            <!doctype html><meta http-equiv="Content-Security-Policy" content="style-src 'none'"><meta name=viewport content="width=device-width,initial-scale=1"><title>Kín</title>
            <h1>Trang cấm style</h1><div id=popup class=popup-ads>Nổ hũ</div><a href="https://nhacai.example/"><img id=nhacai src="/anh/9bet.gif" width=380 height=90></a><p id=chu>Nội dung</p>
            """#)
            default: return LocalServer.Answer(status: 404)
            }
        }
        servers.append(server)
        port.value = Int(try await server.start())
        return port.value
    }

    /// Giữ máy chủ giả sống tới hết bài.
    private final class Held: @unchecked Sendable {
        var value: Int
        init(_ value: Int) { self.value = value }
    }

    /// Mở một trang trong thẻ thật, cỡ bằng iPhone.
    private func openAds(_ path: String, _ rules: String, finds: Bool = true) async throws -> (BrowserModel, BrowserTab, WKWebView) {
        let port = try await adServer()
        let model = BrowserModel()
        await model.blocker.setOwn(rules)
        model.blocker.setFindsBanners(finds, site: "localhost")
        let tab = BrowserTab(browser: model)
        guard let page = URL(string: "http://localhost:\(port)\(path)") else { throw Wrong(text: "link hỏng") }
        tab.open(page)
        guard let web = tab.web else { throw Wrong(text: "không mở được thẻ") }
        web.frame = CGRect(x: 0, y: 0, width: 390, height: 700)
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }.first?.addSubview(web)
        while web.isLoading || web.title?.isEmpty != false { try await Task.sleep(for: .milliseconds(200)) }
        try await Task.sleep(for: .seconds(2.5))
        return (model, tab, web)
    }

    private func ask(_ web: WKWebView, _ script: String, in world: WKContentWorld = .page) async -> Any? {
        await withCheckedContinuation { done in
            web.evaluateJavaScript(script, in: nil, in: world) { done.resume(returning: try? $0.get()) }
        }
    }

    private func picture(_ web: WKWebView, _ name: String) async {
        let setting = WKSnapshotConfiguration()
        setting.snapshotWidth = 390
        guard let image = try? await web.takeSnapshot(configuration: setting), let data = image.jpegData(compressionQuality: 0.6) else { return }
        write("ANH \(name) \(data.base64EncodedString())")
    }

    private func adPage() async throws -> String {
        let rules = """
        localhost##.luat:has-text(Quảng cáo)
        localhost##+js(set, maxAds, 0)
        localhost##+js(acs, document.addEventListener, popunder)
        localhost##+js(rmnt, script, xoaToi=1)
        localhost##+js(aopr, popUpThu)
        localhost##+js(nowoif)
        127.0.0.1##.trong-khung
        127.0.0.1##+js(set, maxAds, 7)
        /quangcao-thu.js
        """
        let (model, tab, web) = try await openAds("/xem", rules)
        defer { tab.sleep(); web.removeFromSuperview() }
        await picture(web, "qc-trang-mau")
        let text = await ask(web, "ketQua()") as? String ?? "không trả lời"
        await model.blocker.setOwn("")
        guard let o = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? JSONMap, let seen = o["thay"] as? [String] else { throw Wrong(text: text) }
        let keep = ["dau", "menu", "tai", "trang", "bia", "ngang", "phim", "chu2"]
        guard seen == keep else { throw Wrong(text: "còn hiện: \(seen.joined(separator: " ")); \(text)") }
        let frame = o.object("tuKhung") ?? [:]
        guard o["maxAds"] as? Int == 0, o["moKhung"] as? Int == 1, o["lanh"] as? Int == 2, o.flag("xoaToi"), o["dungLai"] as? Int == 1, o.flag("mo"), !o.flag("taiQC"),
              frame["qc"] as? Int == 0, frame["phim"] as? Int == 1, frame["maxAds"] as? Int == 7 else { throw Wrong(text: text) }
        guard tab.hiddenBanners > 0 else { throw Wrong(text: "không đếm được banner") }
        return "giữ đủ \(keep.count) phần của trang, ẩn hết quảng cáo, đếm \(tab.hiddenBanners); luật trong khung nhúng chạy"
    }

    private func strictPage() async throws -> String {
        let (_, tab, web) = try await openAds("/kin", "")
        defer { tab.sleep(); web.removeFromSuperview() }
        let look = "['popup','nhacai','chu'].map(function(i){return document.getElementById(i).getClientRects().length}).join()"
        guard let seen = await ask(web, look) as? String, seen == "0,0,1" else { throw Wrong(text: "\(await ask(web, look) ?? "")") }
        tab.startPicking()
        try await Task.sleep(for: .seconds(1))
        await picture(web, "qc-khung-trang-kin")
        guard tab.isPicking, let high = await ask(web, "document.documentElement.lastElementChild.offsetHeight", in: AdPageScript.world) as? Int, high > 90 else { throw Wrong(text: "khung nút không hiện đúng") }
        return "vẫn ẩn được, khung nút cao \(high)"
    }

    private func picking() async throws -> String {
        let (model, tab, web) = try await openAds("/xem", "", finds: false)
        defer { tab.sleep(); web.removeFromSuperview() }
        let look = "JSON.parse(ketQua()).thay.join(' ')"
        guard let before = await ask(web, look) as? String, before.contains("nhacai"), before.contains("day") else { throw Wrong(text: "tắt riêng trang mà vẫn ẩn") }
        tab.startPicking()
        try await Task.sleep(for: .seconds(1))
        let spot = "(function(){var r=document.documentElement.lastElementChild.getBoundingClientRect();return r.top<innerHeight/2?'trên':'dưới'})()"
        guard tab.isPicking, await ask(web, spot, in: AdPageScript.world) as? String == "trên" else { throw Wrong(text: "khung nút vẫn nằm dưới, đè quảng cáo") }
        // Bấm nút đổi chỗ, rồi đổi lại.
        _ = await ask(web, "window.__rpmPick.press('move')", in: AdPageScript.world)
        guard await ask(web, spot, in: AdPageScript.world) as? String == "dưới" else { throw Wrong(text: "nút đổi chỗ không chạy") }
        _ = await ask(web, "window.__rpmPick.press('move')", in: AdPageScript.world)
        func tap(_ x: String, _ y: String) -> String {
            "(function(){var x=\(x),y=\(y);document.elementFromPoint(x,y).dispatchEvent(new MouseEvent('click',{clientX:x,clientY:y,bubbles:true,cancelable:true,composed:true}))})()"
        }
        _ = await ask(web, tap("150", "innerHeight-20"), in: AdPageScript.world)
        _ = await ask(web, "window.__rpmPick.press('up');window.__rpmPick.press('up')", in: AdPageScript.world)
        await picture(web, "qc-chon-day")
        _ = await ask(web, "window.__rpmPick.press('hide')", in: AdPageScript.world)
        try await Task.sleep(for: .seconds(2))
        guard model.blocker.ownText == "localhost###day", !tab.isPicking else { throw Wrong(text: "quy tắc ra: \(model.blocker.ownText)") }
        guard let after = await ask(web, look) as? String, !after.contains("day") else { throw Wrong(text: "chưa ẩn") }
        tab.reload()
        try await Task.sleep(for: .seconds(4))
        guard let again = await ask(web, look) as? String, !again.contains("day"), again.contains("nhacai") else { throw Wrong(text: "tải lại thì hiện lại") }
        // Khung nhúng của máy chủ khác cũng chạm được.
        tab.startPicking()
        try await Task.sleep(for: .seconds(1))
        _ = await ask(web, "document.getElementById('khung').scrollIntoView({block:'center'})", in: AdPageScript.world)
        try await Task.sleep(for: .milliseconds(500))
        let middle = "document.getElementById('khung').getBoundingClientRect()"
        _ = await ask(web, tap("\(middle).left+150", "\(middle).top+120"), in: AdPageScript.world)
        _ = await ask(web, "window.__rpmPick.press('hide')", in: AdPageScript.world)
        try await Task.sleep(for: .seconds(2))
        guard model.blocker.ownText.contains("localhost###khung") else { throw Wrong(text: "không chọn được khung nhúng: \(model.blocker.ownText)") }
        // Lời nhắc hoàn tác.
        guard let undo = model.notice?.action else { throw Wrong(text: "không có lời nhắc hoàn tác") }
        undo()
        try await Task.sleep(for: .seconds(4))
        let end = await ask(web, look) as? String ?? ""
        let rules = model.blocker.ownText
        await model.blocker.setOwn("")
        model.blocker.setFindsBanners(true, site: "localhost")
        guard rules == "localhost###day", end.contains("khung") else { throw Wrong(text: "hoàn tác không chạy: \(rules) / \(end)") }
        return "khung nút tự lên trên, đổi chỗ được, ẩn thanh đáy và khung nhúng, tải lại vẫn ẩn, hoàn tác được"
    }

    /// Một quy tắc WebKit không hiểu làm mất cả nhóm 40 quy tắc đi cùng, mà không báo gì.
    private func hideRules() async throws -> String {
        var texts: [String] = []
        for source in AdBlocker.sources where source.isDefault {
            for address in source.addresses {
                if let (data, status) = try? await get(address), status == 200 { texts.append(String(decoding: data, as: UTF8.self)); break }
            }
        }
        let made = await FilterConverter.convert(texts)
        let selectors = (made.hide + made.generic).compactMap { rule in
            ((try? JSONSerialization.jsonObject(with: Data(rule.utf8))) as? JSONMap)?.object("action")?.text("selector")
        }
        let web = WKWebView(frame: .zero)
        web.loadHTMLString("<p>x</p>", baseURL: nil)
        try await Task.sleep(for: .seconds(1))
        let test = "(function(a){var f=document.createDocumentFragment(),bad=[],n=0;function ok(s){try{f.querySelector(s);return true}catch(e){return false}}a.forEach(function(s){if(ok(s))return;n++;s.split(', ').forEach(function(p){if(!ok(p))bad.push(p)})});return JSON.stringify([n,bad.length,bad.slice(0,25)])})"
        let answer = await ask(web, test + "(\(PageRules.json(selectors)))") as? String ?? "không trả lời"
        guard answer.hasPrefix("[0,") else { throw Wrong(text: "\(texts.count) danh sách, \(selectors.count) nhóm, hỏng: \(answer)") }
        return "\(texts.count) danh sách, \(selectors.count) nhóm, không nhóm nào hỏng"
    }

    private func bigFile() async throws -> String {
        let data = Data((0..<9_500_000).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ $0 >> 8) })
        let server = LocalServer { _ in LocalServer.Answer(type: "video/mp4", body: data) }
        let port = try await server.start()
        let folder = try folder("big")
        guard let url = URL(string: "http://127.0.0.1:\(port)/phim.mp4") else { return "" }
        let file = try await FileDownload.run(url, headers: [:], folder: folder, meter: DownloadMeter()).file
        guard SHA256.hash(data: try Data(contentsOf: file)) == SHA256.hash(data: data) else { throw Wrong(text: "nội dung khác") }
        return "\(data.count) byte khớp"
    }

    private func folder(_ name: String) throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "selftest-" + name)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private var host: LocalServer?

    /// Bốn mẩu phim mẫu của Apple, nếu cần thì dán ảnh giả phía trước; trả về địa chỉ danh sách chỉ có trong máy.
    private func playlist(disguised: Bool) async throws -> URL {
        var parts: [Data] = []
        for i in 0..<4 {
            let (data, status) = try await get(Self.samples + "fileSequence\(i).ts")
            guard status == 200 else { throw Wrong(text: "mẩu \(i): mã \(status)") }
            let fake = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) + Data((0..<90_000).map { _ in UInt8.random(in: 0...255) })
            parts.append(disguised ? fake + data : data)
        }
        let pieces = parts
        let server = LocalServer { path in
            guard let i = Int(path.dropFirst()), pieces.indices.contains(i) else { return LocalServer.Answer(status: 404) }
            return LocalServer.Answer(type: disguised ? "image/png" : "video/mp2t", body: pieces[i])
        }
        host = server
        let port = try await server.start()
        // Không ghi dấu kết thúc, như trang quên ghi.
        let text = "#EXTM3U\r\n#EXT-X-TARGETDURATION:10\r\n" + pieces.indices.map { "#EXTINF:10,\r\nhttp://127.0.0.1:\(port)/\($0)\r\n" }.joined()
        guard let raw = SavedPlaylist.save(text) else { throw Wrong(text: "không ghi được danh sách") }
        var list = try await HLSPlaylist.read(raw, headers: [:])
        guard list.isLive, await !HLSPlaylist.stillGrowing(list, raw, headers: [:], known: [:]) else { throw Wrong(text: "nhận nhầm là trực tiếp") }
        list.isLive = false
        guard let full = list.complete, let copy = SavedPlaylist.save(full) else { throw Wrong(text: "không chép được danh sách") }
        return copy
    }

    private func hls(disguised: Bool) async throws -> String {
        let url = try await playlist(disguised: disguised)
        let got = try await HLSDownload.run(url, audio: nil, headers: [:], folder: try folder("hls"), meter: DownloadMeter())
        guard got.ext == "mp4" else { throw Wrong(text: "ra ." + got.ext) }
        let film = AVURLAsset(url: got.file)
        let seconds = try await film.load(.duration).seconds
        let tracks = try await film.load(.tracks).map { $0.mediaType.rawValue }
        guard seconds > 35, tracks.contains("vide"), tracks.contains("soun"), try await film.load(.isPlayable) else {
            throw Wrong(text: "phim \(seconds) giây, rãnh \(tracks)")
        }
        return String(format: "%.1f giây, ", seconds) + tracks.joined(separator: "+")
    }

    /// File mẫu khoá theo đúng cách bản Android làm (số liệu bịa), rồi tự khoá và mở lại.
    private func loginFile() throws -> String {
        let sample = Data("PKCRED1\nAAECAwQFBgcICQoLDA0ODwABAgMEBQYHCAkKCxB8Fsq3/i5b7IoFjklpne55MTxPNaEBRvFlYJmsezm/cmO/s9vpKG6HcES/Tva1lEXTmpJu0k8cpoPJpLJYbhp0L1OhD2ysObHWxtfiZvdfEijgbROI5Or+cPyEM5ras94OsEFoFaHzIacJaQ13Q9yc7M/iGjY0ZHSpsDEFrwdY8+T4niLPKjZu0dKE0KOtxezCJE5wq8Iyz4rywM6UPwHtXwjcFxDM2KG4tVD4APiWtZZGzKc/utFhPrRahkLB1fUaQQttwI/Anj6NE+xRueQL2ntyMwgXp2gWlEBjzgE4EnksJ4h7dwVmX9wnmoXReKVW0slSAJaEzw==".utf8)
        let nas = try LoginFile.read(sample, "mật khẩu").list("nas")
        guard nas.first?.text("name") == "Nhà", nas.first?.number("port") == 2121, nas.first?.flag("qb") == true else { throw Wrong(text: "đọc file Android sai") }
        do {
            _ = try LoginFile.read(sample, "sai")
            throw Wrong(text: "sai mật khẩu mà vẫn mở")
        } catch is LoginFile.WrongPassword {}
        let mine = try LoginFile.lock(["pikpak": ["username": "thử"]], "abc123")
        guard LoginFile.isLocked(mine), try LoginFile.read(mine, "abc123").object("pikpak")?.text("username") == "thử" else { throw Wrong(text: "tự khoá rồi không mở được") }
        return "đọc được file Android, sai mật khẩu thì báo, tự khoá mở lại đúng"
    }

    /// Trang mẫu tự viết theo đúng cách SubtitleCat ghi link: không có gạch chéo đầu, có gạch chéo, và địa chỉ đầy đủ.
    private func catPages() throws -> String {
        func row(_ link: String, _ name: String, _ from: String) -> String {
            "<tr><td><a href=\"\(link)\">\(name)</a> (translated from \(from))</td><td>12 downloads</td><td>3 languages</td></tr>"
        }
        let html = "<p>4 subtitles found</p><table>" + row("subs/1/A en.html", "bản một", "English") + row("/subs/22/B.html", "bản hai", "Korean")
            + row("https://www.subtitlecat.com/subs/333/C 繁中.html", "bản ba", "Chinese (Traditional)") + row("subs/4/D.html", "bản bốn", "Japanese") + "</table>"
        let all = SubtitleCat.results(in: html), sorted = SubtitleCat.fromJapaneseFirst(all)
        guard all.map(\.number) == ["1", "22", "333", "4"] else { throw Wrong(text: "đọc danh sách sai: \(all.map(\.number))") }
        guard sorted.map(\.number) == ["4", "333", "22", "1"] else { throw Wrong(text: "thứ tự sai: \(sorted.map(\.from))") }
        func pick(_ from: String, _ codes: [String]) -> String {
            let page = codes.map { "<a href='/subs/1/x-\($0).srt'>Download</a>" }.joined()
            return SubtitleCat.Result(SubtitleCat.Result(title: "x", page: all[0].page, info: "", from: from), SubtitleCat.languages(in: page)).source?.code ?? "không"
        }
        let picks = [pick("ko", ["en", "ja", "ko", "vi"]), pick("ko", ["en", "zh-CN", "ja"]), pick("", ["vi", "en", "zh-CN"]), pick("ja", ["en", "vi"]), pick("", ["vi", "es-419"]), pick("", ["vi"])]
        guard picks == ["ko", "ja", "zh-cn", "en", "es-419", "không"] else { throw Wrong(text: "chọn bản gốc sai: \(picks)") }
        return "đọc đủ 4 bản, Nhật, Trung, Hàn rồi Anh; bản gốc để dịch: \(picks.joined(separator: ", "))"
    }

    private func catLive() async throws -> String {
        let found = try await SubtitleCat.search("spirited away")
        guard let first = found.first else { throw Wrong(text: "trang thật không ra bản nào") }
        let read = await SubtitleCat.withLanguages(found, japanese: false)
        guard let one = read.first(where: { !($0.languages ?? []).isEmpty }), let language = one.source ?? one.languages?.first else { throw Wrong(text: "\(found.count) bản nhưng không đọc được tiếng nào") }
        let (cues, spoken) = await SubtitleFile.read(try await SubtitleCat.download(language))
        guard cues.count > 50 else { throw Wrong(text: "file tải về chỉ có \(cues.count) câu") }
        return "\(found.count) bản (bản đầu số \(first.number)), \(read.filter(\.hasVietnamese).count) bản có tiếng Việt; tải bản \(language.code) được \(cues.count) câu, tiếng \(spoken)"
    }

    private static let srtA = "1\n00:00:01,000 --> 00:00:30,000\nBản thứ nhất: hôm nay trời đẹp quá, mình đi dạo nhé!\n\n2\n00:00:31,000 --> 00:01:30,000\nCâu sau của bản thứ nhất\n"
    private static let srtB = "1\n00:00:01,000 --> 00:00:30,000\nBản thứ hai: trời hôm nay đẹp, ta ra ngoài đi bộ đi.\n\n2\n00:00:31,000 --> 00:01:30,000\nCâu sau của bản thứ hai\n"

    // MARK: Vá lỗi 1 đến 15 của mục 69

    private func rightFilm() throws -> String {
        let cases: [(String, String, Bool, Bool)] = [ // phụ đề, phim, nhận khi khác thư mục, nhận khi cùng thư mục
            ("Phim Một S01E02.vi.srt", "Phim Hai S01E02 1080p.mkv", false, true), ("Phim.Mot.2024.S01E02.srt", "Phim Một S01E02 1080p.mkv", true, true),
            ("[Nhom] Phim Mot s01e02.srt", "phim.mot.S01E02.mkv", true, true), ("Phim Mot S01E03.srt", "Phim Mot S01E02.mkv", false, false),
            ("1923 S01E01.srt", "1883 S01E01.mkv", false, true), ("Tập 1.srt", "Tập 1.mkv", false, true), ("01.vi.srt", "01.mp4", false, true), ("Tập 10.srt", "Tập 1.mkv", false, false),
            ("Phim thử web.vi.srt", "Phim thử web.mp4", true, true), ("1917.vi.srt", "1917.mkv", true, true),
        ]
        for (sub, film, far, near) in cases {
            guard SubtitleMatch.belongs(sub, to: film) == far, SubtitleMatch.belongs(sub, to: film, near: true) == near else { throw Wrong(text: "\(sub) với \(film)") }
        }
        // Phim web tải về chỉ tên "Tập 1": phụ đề tải kèm vẫn nhận cho file trong máy, không nhận cho phim khác nguồn.
        let file = try SavedSubtitles.saveBeside(Data(Self.srtA.utf8), film: "Tập 1", tail: "vi", ext: "srt")
        defer { try? SavedSubtitles.remove(file) }
        let here = PlayItem(source: .local, fileId: "Tập 1.mp4", folderId: "", name: "Tập 1.mp4"), away = PlayItem(source: .nas, fileId: "x/Tập 1.mkv", folderId: "", name: "Tập 1.mkv")
        guard SavedSubtitles.list(here).contains(file), !SavedSubtitles.list(away).contains(file) else { throw Wrong(text: "phụ đề tải kèm phim web nhận sai") }
        return "\(cases.count) cặp tên, phụ đề tải kèm phim web"
    }

    private func keepsOthers() throws -> String {
        func film(_ id: String) -> PlayItem { PlayItem(source: .local, fileId: id, folderId: "", name: "Tập 7.mp4") }
        let one = film("a/Tập 7.mp4"), two = film("b/Tập 7.mp4"), name = "Tập 7.thu.vi"
        var made: Set<URL> = []
        defer { made.forEach { try? SavedSubtitles.remove($0) } }
        // File anh tự chép vào, trùng tên.
        let own = SavedSubtitles.folder.appending(path: name + ".srt")
        try FileManager.default.createDirectory(at: SavedSubtitles.folder, withIntermediateDirectories: true)
        try Data("của anh".utf8).write(to: own)
        made.insert(own)
        let a = try SavedSubtitles.keep(Data("A".utf8), name: name, for: one), b = try SavedSubtitles.keep(Data("B".utf8), name: name, for: two)
        let c = try SavedSubtitles.keep(Data("C".utf8), name: name, for: one, source: "file khác")
        let again = try SavedSubtitles.keep(Data("A2".utf8), name: name, for: one)
        made.formUnion([a, b, c, again])
        func text(_ url: URL) -> String { (try? String(contentsOf: url, encoding: .utf8)) ?? "mất" }
        guard Set([own, a, b, c]).count == 4, again == a, [own, a, b, c].map(text) == ["của anh", "A2", "B", "C"] else { throw Wrong(text: "đè nhầm: \([own, a, b, c].map(text))") }
        guard SavedSubtitles.list(one).contains(a), !SavedSubtitles.list(one).contains(b) else { throw Wrong(text: "phim không nhận đúng file AI của mình") }
        let draft = "Tập 7.dang-do.thu.goc"
        let half = try SavedSubtitles.keep(Data("dở".utf8), name: draft, for: one), other = try SavedSubtitles.keep(Data("dở 2".utf8), name: draft, for: two)
        made.formUnion([half, other])
        guard !SavedSubtitles.list(one).contains(half) else { throw Wrong(text: "bản dở bị tự mở") }
        made.insert(try SavedSubtitles.keep(Data("đủ".utf8), name: "Tập 7.thu.goc", for: one, draft: draft))
        guard text(half) == "mất", text(other) == "dở 2" else { throw Wrong(text: "dọn bản dở sai: \(text(half)), \(text(other))") }
        return "không đè file của anh, của phim khác, của nguồn khác; bấm lại ghi đè đúng bản; có bản đủ thì bỏ bản dở của phim đó"
    }

    private func missingFirstPiece() throws -> String {
        func piece(_ ticks: Int, _ at: String, _ text: String) -> String { "WEBVTT\nX-TIMESTAMP-MAP=MPEGTS:\(ticks),LOCAL:00:00:00.000\n\n00:0\(at).000 --> 00:0\(at).900\n\(text)\n" }
        let starts = WebSubtitles.starts("#EXTM3U\n#EXTINF:6,\na.vtt\n#EXTINF:6.0,x\nb.vtt\n#EXTINF:6,\nc.vtt\n")
        guard starts == [0, 6000, 12_000] else { throw Wrong(text: "giờ các mẩu: \(starts)") }
        // Giờ tính từ đầu mẩu của mình.
        let own = [piece(900_000, "1", "Một"), piece(1_440_000, "1", "Hai"), piece(1_980_000, "1", "Ba")]
        // Giờ tính từ đầu phim, mốc nào cũng như nhau.
        let whole = [piece(900_000, "1", "Một"), piece(900_000, "7", "Hai"), piece(900_000, "8", "Ba")]
        func times(_ all: [String]) -> [Int64] { WebSubtitles.merge(all, starts: starts).map(\.start) }
        guard times(own) == [1000, 7000, 13_000], times([""] + own.dropFirst()) == [7000, 13_000], times([own[0], "", own[2]]) == [1000, 13_000],
              times(whole) == [1000, 7000, 8000], times([""] + whole.dropFirst()) == [7000, 8000] else {
            throw Wrong(text: "lệch giờ: \(times([""] + own.dropFirst())), \(times([""] + whole.dropFirst()))")
        }
        let long = "The company paid them more than 1,000,000 dollars in version 3.5 of the contract, and nobody noticed it at all."
        let lines = LineCut.split(long, ms: 0)
        guard lines.joined(separator: " ") == long, lines.contains(where: { $0.contains("1,000,000") }), lines.contains(where: { $0.contains("3.5") }), lines.count >= 2 else { throw Wrong(text: "cắt giữa số: \(lines)") }
        let japanese = "この会社の売り上げは去年より多くてだいたい1,000,000円ぐらいになりましたと言っていました。"
        guard LineCut.split(japanese, ms: 0).joined() == japanese, !LineCut.split(japanese, ms: 0).contains(where: { $0.hasSuffix(",") }) else { throw Wrong(text: "cắt giữa số tiếng Nhật") }
        return "thiếu mẩu đầu vẫn đúng giờ cả hai kiểu; " + lines.joined(separator: " / ")
    }

    private func smallRules() throws -> String {
        for (typed, want) in [("192.168.1.10:5000/web", "http://192.168.1.10:5000/web"), ("10.0.0.1", "http://10.0.0.1"), ("localhost:8080", "http://localhost:8080"), ("nas.local", "http://nas.local"),
                              ("example.com/a", "https://example.com/a"), ("http://192.168.1.10", "http://192.168.1.10")] {
            guard WebAddress.url(from: typed)?.absoluteString == want else { throw Wrong(text: "\(typed) ra \(WebAddress.url(from: typed)?.absoluteString ?? "trống")") }
        }
        for typed in ["1.2.3", "300.1.1.1", "phim 10.0.0.1"] where WebAddress.url(from: typed)?.path != "/search" && WebAddress.url(from: typed)?.host != "duckduckgo.com" { throw Wrong(text: "\(typed) không đi tìm") }
        guard MovieSources.isAbsent(404), !MovieSources.isAbsent(403), !MovieSources.isAbsent(429) else { throw Wrong(text: "bị chặn mà coi là không có phim") }
        guard DownloadManager.isPassing(URLError(.notConnectedToInternet)), DownloadManager.isPassing(DownloadNet.refusal(503)), DownloadManager.isPassing(DownloadNet.refusal(429)), DownloadManager.isPassing(POSIXError(.ECONNRESET)),
              !DownloadManager.isPassing(DownloadNet.refusal(404)), !DownloadManager.isPassing(URLError(.cancelled)), !DownloadManager.isPassing(CancellationError()) else { throw Wrong(text: "phân loại lỗi tải sai") }
        guard !SubtitleModel.isStuck(since: nil), !SubtitleModel.isStuck(since: Date()), SubtitleModel.isStuck(since: Date().addingTimeInterval(-31)) else { throw Wrong(text: "bộ dịch im lâu mà phim vẫn chờ") }
        guard HeardFilm.pause(after: 4) == 20, HeardFilm.pause(after: 14) == 120 else { throw Wrong(text: "nhịp thử nghe lại sai") }
        AdBlocker.keepText("||a.b^", "thu-cat")
        guard AdBlocker.keptText("thu-cat") == "||a.b^", AdBlocker.keptText("thu-khong-co") == nil else { throw Wrong(text: "không cất được chữ bộ lọc") }
        let translators = Translators(), before = translators.edition, preferred = translators.preferred
        translators.preferred = preferred
        guard translators.edition > before else { throw Wrong(text: "đổi bộ dịch mà phim không biết") }
        func video(_ name: String, _ kind: FoundVideo.Kind, refused: Int? = nil) -> FoundVideo {
            FoundVideo(url: URL.temporaryDirectory.appending(path: name), kind: kind, page: "", agent: "", title: name, refused: refused)
        }
        guard BrowserTab.leastUseful([video("a", .file, refused: 403), video("b", .file), video("c", .hls)]) == 0, BrowserTab.leastUseful([video("a", .file), video("b", .file), video("c", .hls)]) == 1,
              BrowserTab.leastUseful([video("a", .hls), video("b", .hls)]) == 1 else { throw Wrong(text: "bỏ nhầm video") }
        return "địa chỉ trong nhà, mã 403/429, lỗi tải, nhịp thử lại, bản cất bộ lọc, chọn video bỏ đi"
    }

    private func offlineGemini() async throws -> String {
        let name = "thu-gemini-\(UUID())"
        guard let store = UserDefaults(suiteName: name) else { return "" }
        defer { store.removePersistentDomain(forName: name) }
        store.set(try JSONEncoder().encode([GeminiClient.Model(id: "gemini-3.8-flash", label: "Gemini 3.8 Flash", perMinute: 5, perDay: 20)]), forKey: "gemini.chain")
        // Cổng 9 không ai nghe: như lúc mất mạng.
        let gemini = GeminiClient(api: "http://127.0.0.1:9/v1beta/", store: store, patience: 5, gemmaPatience: 5, key: { "khoa-gia" })
        do {
            _ = try await gemini.translate(context: [], lines: ["x"], source: "en", heard: true)
            throw Wrong(text: "không có mạng mà vẫn dịch được")
        } catch is URLError {}
        let used = store.data(forKey: "gemini.usage").flatMap { try? JSONDecoder().decode(GeminiClient.Usage.self, from: $0) }
        guard used?.calls["gemini-3.8-flash", default: 0] ?? 0 == 0 else { throw Wrong(text: "mất lượt oan: \(used?.calls ?? [:])") }
        return "không trừ lượt nào"
    }

    /// Máy chủ trả vài khúc rồi báo 503 một lúc, sau đó chạy lại.
    private actor Busy {
        private var asked = 0
        private(set) var refused = 0
        func isDown() -> Bool {
            asked += 1
            guard asked > 2, asked <= 9 else { return false }
            refused += 1
            return true
        }
    }

    private func busyServer() async throws -> String {
        let data = Data((0..<8_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ $0 >> 8) }), busy = Busy()
        let server = LocalServer { _ in await busy.isDown() ? LocalServer.Answer(status: 503) : LocalServer.Answer(type: "video/mp4", body: data) }
        defer { withExtendedLifetime(server) {} }
        guard let url = URL(string: "http://127.0.0.1:\(try await server.start())/phim.mp4") else { return "" }
        let usual = DownloadManager.breakPause
        DownloadManager.breakPause = 1
        defer { DownloadManager.breakPause = usual }
        let manager = DownloadManager(catalog: Catalog(pikpak: PikPakModel(), nas: NasModel()))
        let job = DownloadJob(name: "thu-may-chu-ban.mp4", kind: .file, url: url)
        manager.add(job)
        defer { manager.remove(job.id) }
        var told = false
        while true {
            try await Task.sleep(for: .milliseconds(200))
            if manager.notes[job.id]?.contains("đang bận") == true { told = true }
            guard let now = manager.jobs.first(where: { $0.id == job.id }) else { throw Wrong(text: "mất việc tải") }
            if now.state == .failed { throw Wrong(text: "báo hỏng: \(now.message ?? "")") }
            guard now.state == .done, let saved = now.saved else { continue }
            let file = LocalFiles.url(saved)
            defer { try? FileManager.default.removeItem(at: file) }
            guard try Data(contentsOf: file) == data, told else { throw Wrong(text: told ? "file sai nội dung" : "không báo máy chủ bận") }
            return "bị từ chối \(await busy.refused) lần, tự tải tiếp đủ \(data.count) byte"
        }
    }

    private func pageTurns() async throws -> String {
        let server = LocalServer { path in
            if path.hasSuffix(".m3u8") { return LocalServer.Answer(type: "application/vnd.apple.mpegurl", body: Data("#EXTM3U\n#EXT-X-TARGETDURATION:6\n#EXTINF:6,\na.ts\n#EXT-X-ENDLIST\n".utf8)) }
            return path == "/mot" ? LocalServer.Answer(type: "text/html", body: Data("<title>Thử</title><script>fetch('/a.m3u8')</script>".utf8)) : LocalServer.Answer(status: 404)
        }
        defer { withExtendedLifetime(server) {} }
        guard let page = URL(string: "http://127.0.0.1:\(try await server.start())/mot") else { return "" }
        let tab = BrowserTab(browser: BrowserModel())
        tab.open(page)
        defer { tab.sleep() }
        func names() -> [String] { tab.videos.map(\.url.lastPathComponent) }
        func wait(for want: [String]) async throws {
            let until = Date().addingTimeInterval(12)
            while names() != want { if Date() > until { throw Wrong(text: "chờ \(want), đang có \(names())") } else { try await Task.sleep(for: .milliseconds(100)) } }
        }
        func turn(_ path: String, _ film: String?) async throws {
            try await Task.sleep(for: .seconds(4))
            _ = try? await tab.web?.evaluateJavaScript("history.pushState({},'','\(path)');\(film.map { "fetch('\($0)');" } ?? "")0")
        }
        try await wait(for: ["a.m3u8"])
        try await turn("/mot?t=5", nil)
        try await Task.sleep(for: .seconds(1))
        guard names() == ["a.m3u8"] else { throw Wrong(text: "đổi địa chỉ mà vẫn phim đó lại mất video: \(names())") }
        try await turn("/hai", "/b.m3u8")
        try await wait(for: ["b.m3u8"])
        // Lặp vài lượt: tin báo video và tin đổi địa chỉ tới trước sau không chừng.
        for _ in 0..<4 {
            try await turn("/mot", "/a.m3u8")
            try await wait(for: ["a.m3u8"])
            try await turn("/hai", "/b.m3u8")
            try await wait(for: ["b.m3u8"])
        }
        return "sang phim khác chỉ còn video của phim đó, quay lại phim cũ vẫn bắt được"
    }

    private func keepsTracks() async throws -> String {
        let (catalog, list) = try await twoFilms()
        let model = try await watch("Phim 02.mkv", catalog, list)
        defer { model.close(); model.surface.removeFromSuperview() }
        while model.subtitleTracks.filter({ $0.id != -1 }).isEmpty { try await Task.sleep(for: .milliseconds(100)) }
        guard let track = model.subtitleTracks.first(where: { $0.id != -1 }) else { throw Wrong(text: "không có rãnh") }
        for want in [track.id, -1] {
            model.selectSubtitle(want)
            try await Task.sleep(for: .seconds(1))
            model.reopenAsIfFloated()
            try await playing(model)
            try await Task.sleep(for: .seconds(3))
            guard model.insideTrack == want else { throw Wrong(text: "mở lại ra rãnh \(model.insideTrack), đã chọn \(want)") }
        }
        return "bật rãnh \(track.id) và tắt hẳn, mở lại đều giữ nguyên"
    }

    // MARK: Vá lỗi 16 đến 25 của mục 69

    private func oddSubtitleFiles() throws -> String {
        func line(_ text: String) -> String { "Dialogue: 0,0:00:01.00,0:00:02.00,D,,0,0,0,," + text }
        let signs: [String] = [#"{\an7\p1}m 0 0 l 100 0 100 50{\p0}"#, #"{\i1}Chào{\i0}, anh"#, #"{\p1}m 0 0{\p0}Sau hình"#, #"{\pos(1,2)}Giữ {ngoặc"#]
        let head = "[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n"
        let ass: String = head + signs.map { line($0) }.joined(separator: "\n")
        let drawn = SubtitleFile.parse(ass).map(\.text)
        guard drawn == ["Chào, anh", "Sau hình", "Giữ {ngoặc"] else { throw Wrong(text: "ASS: \(drawn)") }
        let tight = SubtitleFile.parse("1\n00:00:01,000 --> 00:00:02,000\nMột\n2\n00:00:03,000 --> 00:00:04,000\nMấy giờ?\n5\n3\n00:00:05,000 --> 00:00:06,000\n10\n\n4\n00:00:07,000 --> 00:00:08,000\n9").map(\.text)
        guard tight == ["Một", "Mấy giờ?\n5", "10", "9"] else { throw Wrong(text: "SRT thiếu dòng trống: \(tight)") }
        let marks = SubtitleFile.parse("1\n00:00:01,000 --> 00:00:02,000\n&quot;It&#39;s&quot; R&amp;B &#x2019; &lt;3 &amp;quot;\n").first?.text
        guard marks == "\"It's\" R&B \u{2019} <3 &quot;" else { throw Wrong(text: "ký hiệu HTML: \(marks ?? "trống")") }

        let viet = "1\r\n00:00:01,000 --> 00:00:02,000\r\nĐêm nay trời đẹp, đường về nhà người thương ở đâu?\r\n\r\n"
        let japanese = "1\r\n00:00:01,000 --> 00:00:02,000\r\n今日はとてもいい天気ですね。映画を見に行きましょう。\r\n\r\n"
        for (name, text) in [("Việt", viet), ("Nhật", japanese)] {
            for (kind, code) in [("LE", String.Encoding.utf16LittleEndian), ("BE", .utf16BigEndian)] {
                guard let data = text.data(using: code), SubtitleFile.decode(data) == text else { throw Wrong(text: "UTF-16 \(kind) không dấu đầu, tiếng \(name)") }
            }
        }
        for (name, code) in [("Shift-JIS", String.Encoding.shiftJIS), ("EUC-JP", .japaneseEUC)] {
            guard let data = japanese.data(using: code), SubtitleFile.decode(data) == japanese else { throw Wrong(text: "không đọc được " + name) }
        }
        var broken = Data(String(repeating: viet, count: 20).utf8)
        broken.insert(0xFF, at: 60)
        let read = SubtitleFile.decode(broken)
        guard SubtitleFile.parse(read).count == 20, read.contains("đường về nhà người thương") else { throw Wrong(text: "UTF-8 hỏng một byte bị đoán sang bảng mã khác") }
        // Windows-1258: Đ, ê, ư, ơ có sẵn; dấu thanh là chữ rời đứng sau.
        var old = Data("Anh ".utf8)
        old.append(contentsOf: [0xF0, 0xE3])
        old.append(Data(" th".utf8))
        old.append(contentsOf: [0xFD, 0xF5])
        old.append(Data("ng em, ".utf8))
        old.append(0xF0)
        old.append(Data("i ch".utf8))
        old.append(0xFD)
        old.append(Data("a?".utf8))
        guard SubtitleFile.decode(old) == "Anh đă thương em, đi chưa?" else { throw Wrong(text: "Windows-1258: " + SubtitleFile.decode(old)) }
        return "hình vẽ ASS, số thứ tự dính, ký hiệu HTML, UTF-16 không dấu đầu, Shift-JIS, EUC-JP, UTF-8 hỏng, Windows-1258"
    }

    private actor Count {
        private(set) var n = 0
        func add() { n += 1 }
    }

    private func subtitleOdds() async throws -> String {
        let parts = ["WEBVTT\n\n00:01.000 --> 00:02.000\nMột\n\n", "WEBVTT\n\n00:07.000 --> 00:08.000\nHai\n\n", "WEBVTT\n\n00:13.000 --> 00:14.000\nBa\n\n"].map { Data($0.utf8) }
        let file = parts.reduce(Data(), +), asked = Count()
        var list = "#EXTM3U\n", at = 0
        for part in parts {
            list += "#EXTINF:6,\n#EXT-X-BYTERANGE:\(part.count)@\(at)\ntat-ca.vtt\n"
            at += part.count
        }
        let text = list + "#EXT-X-ENDLIST\n"
        let server = LocalServer { path in
            if path == "/tat-ca.vtt" {
                await asked.add()
                return LocalServer.Answer(type: "text/vtt", body: file)
            }
            return LocalServer.Answer(type: "application/vnd.apple.mpegurl", body: Data(text.utf8))
        }
        defer { withExtendedLifetime(server) {} }
        let port = try await server.start()
        let got = SubtitleFile.parse(SubtitleFile.decode(try await WebSubtitles.load(WebSubtitle(url: "http://127.0.0.1:\(port)/vi-\(UUID()).m3u8"), headers: [:])))
        guard got.map(\.text) == ["Một", "Hai", "Ba"], got.map(\.start) == [1000, 7000, 13_000], await asked.n == 1 else { throw Wrong(text: "BYTERANGE: \(got.map(\.text)), hỏi \(await asked.n) lần") }

        guard let home = URL(string: "https://a.example/list.m3u8"), let near = URL(string: "https://a.example/1.vtt"), let far = URL(string: "https://b.example/1.vtt") else { return "" }
        let given = ["Cookie": "a=1", "Authorization": "x", "Referer": "https://a.example/"]
        let same = WebSubtitles.headers(given, for: near, home: home, cookie: "a=2"), other = WebSubtitles.headers(given, for: far, home: home, cookie: nil)
        guard same == ["Cookie": "a=2", "Authorization": "x", "Referer": "https://a.example/"], other == ["Referer": "https://a.example/"] else {
            throw Wrong(text: "cookie gửi nhầm máy chủ: \(same), \(other)")
        }

        let film = String(repeating: "Tên phim rất dài ", count: 20), item = PlayItem(source: .local, fileId: "dai.mp4", folderId: "", name: film + ".mp4")
        let raw = try SavedSubtitles.keep(Data("gốc".utf8), name: film + ".thu.goc", for: item), viet = try SavedSubtitles.keep(Data("dịch".utf8), name: film + ".thu.vi", for: item)
        defer { for url in Set([raw, viet]) { try? SavedSubtitles.remove(url) } }
        guard raw != viet, raw.lastPathComponent.hasSuffix(".goc.srt"), viet.lastPathComponent.hasSuffix(".vi.srt"), raw.lastPathComponent.utf8.count < 230 else { throw Wrong(text: "tên dài: \(viet.lastPathComponent)") }

        let full = (0..<NameList.most).map { FixedName(original: "ten\($0)", vietnamese: "Tên \($0)") }
        let new = FixedName(original: "moi", vietnamese: "Mới"), five = FixedName(original: "TEN5", vietnamese: "Năm")
        let changed = NameList.put(five, in: full), renamed = NameList.put(new, in: full, editing: "ten7")
        guard NameList.put(new, in: full) == nil, changed?[5].vietnamese == "Năm", renamed?[7].original == "moi", NameList.put(new, in: [])?.count == 1 else {
            throw Wrong(text: "bảng tên riêng vượt mức hoặc không sửa được")
        }

        let heard = HeardFilm(.foreign, film: "thu-khong-cat-duoc", track: nil) { throw Wrong(text: "không mở tiếng") }
        let saved = try heard.savesAfterTrouble()
        guard saved.told, saved.healed, HeardFilm.whyUnsaved(CocoaError(.fileWriteOutOfSpace)).contains("hết chỗ") else { throw Wrong(text: "không báo khi không cất được: \(saved)") }
        return "một file tải một lần, cookie đúng máy chủ, tên dài giữ đuôi, bảng 200 tên không vượt, không cất được thì báo và cất lại"
    }

    private func refusedLines() async throws -> String {
        let item = PlayItem(source: .local, fileId: "thu/ZZZQ-903.mp4", folderId: "", name: "ZZZQ-903.mp4")
        let model = SubtitleModel(catalog: Catalog(pikpak: PikPakModel(), nas: NasModel()), translators: Translators())
        defer {
            model.close()
            SavedSubtitles.all().filter { $0.lastPathComponent.hasPrefix("ZZZQ-903") }.forEach { try? SavedSubtitles.remove($0) }
        }
        try model.add(Data("1\n00:00:01,000 --> 00:00:02,000\nThe ship arrives tomorrow afternoon.\n\n2\n00:00:03,000 --> 00:00:04,000\nPlease open the door for me.\n".utf8), name: "ZZZQ-903 tieng anh", for: item)
        while model.isLoading { try await Task.sleep(for: .milliseconds(50)) }
        model.translates = true
        func names() -> [String] { SavedSubtitles.all().map(\.lastPathComponent).filter { $0.hasPrefix("ZZZQ-903") && $0.hasSuffix(".vi.srt") } }
        model.pretendTranslated(["Tàu tới chiều mai."])
        _ = model.saveNow(for: item)
        guard names().count == 1, names()[0].contains(".dang-do.") else { throw Wrong(text: "chưa dịch xong mà ghi là đủ: \(names())") }
        model.pretendTranslated(["Tàu tới chiều mai.", ""])
        let told = model.saveNow(for: item)
        guard names().count == 1, !names()[0].contains(".dang-do."), told.contains("1 câu dịch") else { throw Wrong(text: "câu không chịu dịch làm file dở mãi: \(names()), \(told)") }
        let text = try String(contentsOf: SavedSubtitles.folder.appending(path: names()[0]), encoding: .utf8)
        guard text.contains("Tàu tới"), text.contains("Please open") else { throw Wrong(text: "file thiếu câu: \(text)") }
        return "đủ câu trả lời thì là bản đủ, câu không chịu dịch giữ lời gốc, bản dở được dọn"
    }

    private func laterRules() throws -> String {
        let copies = [("ABC-123.mp4", "ABC-123-C.mp4", true), ("ABC-123 4K.mp4", "ABC-123.mkv", true), ("ABC-123-cd1.mp4", "ABC-123-cd2.mp4", false),
                      ("ABC-123-A.mp4", "ABC-123-B.mp4", false), ("ABC-123.mp4", "ABC-124.mp4", false), ("BBC 100 S01E01.mkv", "BBC 100 S01E02.mkv", false),
                      ("Phim hay tập 1.mp4", "Phim hay tập 2.mp4", false)]
        for (now, next, want) in copies where PlayerModel.isCopy(next, of: now) != want { throw Wrong(text: "\(now) rồi \(next) đoán sai") }
        let typed = "https://a.vn/phim\nhttps://a.vn/phim2 https://a.vn/phim"
        let left = PastedLinks.without("https://a.vn/phim", in: typed)
        guard left == "https://a.vn/phim2" else { throw Wrong(text: "bỏ link còn: \(left)") }
        let hosts: [(String, String, Int?)] = [("smb://192.168.1.5:4450/Phim", "192.168.1.5", 4450), ("ftp://son@nas.local", "nas.local", nil), ("fe80::1", "fe80::1", nil), (" nas ", "nas", nil)]
        for (text, host, port) in hosts {
            let got = NasForm.hostAndPort(text)
            guard got.host == host, got.port == port else { throw Wrong(text: "\(text) ra \(got)") }
        }
        let rows: [(String, String, Int64)] = [("drwxr-xr-x 2 a b 4096 Jan 1 12:00 Phim bộ", "Phim bộ", 0), ("-rw-r--r-- 1 Son Hoang Domain Users 734003200 Dec 31 2025 Phim 1 2024.mkv", "Phim 1 2024.mkv", 734_003_200),
                                               ("-rw-r--r-- 1 1000 1000 99 Feb 03 09:05 a.srt", "a.srt", 99)]
        for (line, name, size) in rows {
            guard let file = FTPClient.humanLine(line, in: ""), file.name == name, file.isFolder || file.size == size else { throw Wrong(text: "FTP đọc sai: \(line)") }
        }
        guard PikPakAPI.isPassing(503, "HTTP 503"), PikPakAPI.isPassing(8, "resource_exhausted"), !PikPakAPI.isPassing(4022, "invalid_account_or_password") else { throw Wrong(text: "phân loại lỗi PikPak sai") }
        guard NasError.isLogin(POSIXError(.EACCES)), !NasError.isLogin(POSIXError(.ETIMEDOUT)), !NasError.isLogin(NasError("x")) else { throw Wrong(text: "phân loại lỗi NAS sai") }
        let long = DownloadManager.safe(String(repeating: "Đường về nhà ", count: 40))
        guard LocalFiles.nameSize(long) <= 210 else { throw Wrong(text: "tên dài \(LocalFiles.nameSize(long)) byte") }
        var live = HLSPlaylist()
        live.body = "#EXTM3U\n#EXT-X-TARGETDURATION:4\n#EXT-X-MEDIA-SEQUENCE:812\n#EXTINF:4,\na.ts\n"
        guard live.isSliding else { throw Wrong(text: "kênh trực tiếp không nhận ra") }
        return "\(copies.count) cặp tên, \(hosts.count) địa chỉ, \(rows.count) dòng FTP"
    }

    /// Cùng dung lượng mà dấu ETag khác: nội dung khác thì tải lại hết, nội dung y nguyên thì giữ khúc đã có.
    private func changedFile() async throws -> String {
        let size = 9_500_000, step = 4 * 1024 * 1024
        let new = Data((0..<size).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ $0 >> 8) })
        let server = LocalServer { _ in LocalServer.Answer(type: "video/mp4", body: new, etag: "\"moi\"") }
        defer { withExtendedLifetime(server) {} }
        guard let url = URL(string: "http://127.0.0.1:\(try await server.start())/phim.mp4") else { return "" }
        func run(_ first: Data) async throws -> Data {
            let folder = try folder("changed")
            var part = Data(count: size)
            part.replaceSubrange(0..<step, with: first)
            try part.write(to: folder.appending(path: "file.part"))
            let plan: JSONMap = ["size": size, "tag": "\"cu\"", "done": [0]]
            try JSONSerialization.data(withJSONObject: plan).write(to: folder.appending(path: "plan.json"))
            return try Data(contentsOf: try await FileDownload.run(url, headers: [:], folder: folder, meter: DownloadMeter()).file)
        }
        guard try await run(Data(repeating: 7, count: step)) == new else { throw Wrong(text: "trộn phần cũ với file mới") }
        // Một byte lạ ngoài đoạn đem so: còn nằm đó tức là khúc cũ được giữ, không tải lại.
        var had = Data(new.prefix(step))
        had[1_000_000] ^= 0xFF
        let kept = try await run(had)
        guard kept[1_000_000] == had[1_000_000], kept.suffix(1000) == new.suffix(1000) else { throw Wrong(text: "link mới mà tải lại từ đầu") }
        return "file khác thì bỏ, link mới thì tải tiếp"
    }

    private func goneFilm() throws -> String {
        let name = "ZZZQ-778.thu.mp4", films = MyFilms.shared
        try Data([1]).write(to: LocalFiles.url(name))
        let film = PlayItem(source: .local, fileId: name, folderId: "", name: name)
        if !films.isListed(film) { films.toggleList(film) }
        defer {
            if films.isListed(film) { films.toggleList(film) }
            try? FileManager.default.removeItem(at: LocalFiles.url(name))
        }
        _ = films.dropMissing()
        guard films.isListed(film) else { throw Wrong(text: "file còn mà bị bỏ") }
        let gone = try LocalFiles.setAside(name)
        let relist = films.dropMissing()
        guard !films.isListed(film) else { throw Wrong(text: "xoá rồi vẫn còn trong danh sách") }
        try gone.restore()
        relist()
        guard films.isListed(film) else { throw Wrong(text: "hoàn tác không trả lại") }
        return "bỏ đúng, trả lại đúng"
    }

    private func refusals() async throws -> String {
        let google = LocalServer { path in
            func json(_ value: Any, _ status: Int = 200) -> LocalServer.Answer {
                LocalServer.Answer(status: status, type: "application/json", body: (try? JSONSerialization.data(withJSONObject: value)) ?? Data())
            }
            guard path.contains(":generateContent") else {
                let names = ["gemini-3.8-flash", "gemini-3.1-flash-lite"]
                return json(["models": names.map { ["name": "models/" + $0, "displayName": $0, "supportedGenerationMethods": ["generateContent"]] as [String: Any] }])
            }
            if path.contains("gemini-3.1-flash-lite") || path.contains("khoa") { return json(["candidates": [["content": ["parts": [["text": "[{\"i\":0,\"t\":\"chào\"}]"]]]]]]) }
            return json(["error": ["code": 403, "message": "The caller does not have permission", "status": "PERMISSION_DENIED"]], 403)
        }
        defer { withExtendedLifetime(google) {} }
        let port = try await google.start(), name = "thu-gemini-\(UUID())"
        guard let store = UserDefaults(suiteName: name) else { return "" }
        defer { store.removePersistentDomain(forName: name) }
        let gemini = GeminiClient(api: "http://127.0.0.1:\(port)/v1beta/", store: store, patience: 5, gemmaPatience: 5, key: { "khoa-gia" })
        let out = try await gemini.translate(context: [], lines: ["hi"], source: "en", heard: true)
        guard out.first == "chào" else { throw Wrong(text: "cấm một mô hình mà không sang mô hình khác: \(out)") }

        let box = LocalServer { path in path.contains("torrents/add") ? LocalServer.Answer(status: 409) : LocalServer.Answer(body: Data("Ok.".utf8)) }
        defer { withExtendedLifetime(box) {} }
        let qbit = QBittorrent(user: "", password: "", port: Int(try await box.start())) { "127.0.0.1" }
        do {
            try await qbit.add("magnet:?xt=urn:btih:0")
            throw Wrong(text: "409 mà coi là đã thêm")
        } catch let error as NasError { guard error.text.contains("đã có sẵn") else { throw Wrong(text: error.text) } }
        return "sang mô hình khác, báo magnet đã có sẵn"
    }

    private func hideExceptions() async throws -> String {
        let lists = """
        ##.quang-cao
        ##.go-moi-noi
        a.vn,b.vn##.rieng
        c.vn##.con
        """
        let own = "#@#.go-moi-noi\nb.vn#@#.rieng\n@@||localhost^$generichide\n||x.vn^"
        let exceptions = AdBlocker.exceptions(in: own)
        guard !exceptions.contains("x.vn") else { throw Wrong(text: "lấy nhầm quy tắc chặn") }
        let made = await FilterConverter.convert([lists, exceptions])
        let hide = made.hide.joined(separator: " "), generic = made.generic.joined(separator: " ")
        guard !generic.contains("go-moi-noi"), generic.contains("quang-cao"), hide.contains("a.vn"), !hide.contains("b.vn"), hide.contains("c.vn"), made.allowGeneric.count == 1 else {
            throw Wrong(text: "đổi sai: \(hide) / \(generic) / \(made.allowGeneric)")
        }
        // WebKit thật: trang được miễn thì hiện, trang không được miễn thì ẩn.
        guard let store = WKContentRuleListStore.default() else { return "" }
        let json = "[" + (made.generic + made.allowGeneric).joined(separator: ",") + "]"
        let list: WKContentRuleList? = await withCheckedContinuation { done in
            store.compileContentRuleList(forIdentifier: "thu-mien", encodedContentRuleList: json) { list, _ in done.resume(returning: list) }
        }
        guard let list else { throw Wrong(text: "WebKit không nhận") }
        defer { store.removeContentRuleList(forIdentifier: "thu-mien") { _ in } }
        let server = LocalServer { _ in LocalServer.Answer(type: "text/html; charset=utf-8", body: Data("<title>x</title><p class=quang-cao id=q>x</p>".utf8)) }
        defer { withExtendedLifetime(server) {} }
        let port = try await server.start()
        var seen: [String] = []
        for host in ["localhost", "127.0.0.1"] {
            let config = WKWebViewConfiguration()
            config.userContentController.add(list)
            let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 300, height: 300), configuration: config)
            guard let url = URL(string: "http://\(host):\(port)/") else { continue }
            web.load(URLRequest(url: url))
            while web.isLoading || web.title?.isEmpty != false { try await Task.sleep(for: .milliseconds(200)) }
            try await Task.sleep(for: .seconds(1))
            seen.append("\(await ask(web, "getComputedStyle(document.getElementById('q')).display") as? String ?? "?")")
        }
        guard seen == ["block", "none"] else { throw Wrong(text: "miễn sai: \(seen)") }

        // Quy tắc sai bỏ riêng: luật tự viết còn lại vẫn chạy.
        let blocker = AdBlocker(), before = blocker.ownText
        await blocker.setOwn("||quangcao-thu.vn^\nlocalhost##.mot")
        let rules = blocker.rules.contains { $0.identifier == "own" }, error = blocker.ownError
        await blocker.setOwn(before)
        guard rules, error == nil else { throw Wrong(text: "luật tự viết không chạy: \(error ?? "")") }
        return "gỡ, miễn đúng trang"
    }

    private func subtitleFolder() throws -> String {
        let one = PlayItem(source: .local, fileId: "thu/ZZZQ-901.mp4", folderId: "", name: "ZZZQ-901.mp4")
        let same = PlayItem(source: .local, fileId: "thu/zzzq-901 4K.mkv", folderId: "", name: "zzzq-901 4K.mkv")
        let other = PlayItem(source: .local, fileId: "thu/ZZZQ-902.mp4", folderId: "", name: "ZZZQ-902.mp4")
        let data = Data(Self.srtA.utf8)
        var made: [URL] = []
        defer { made.forEach { try? SavedSubtitles.remove($0) } }
        // Như Bản 15: file nằm trong thư mục ẩn mang mã băm của phim thì phải được dồn về, phim vẫn nhận.
        let hidden = URL.applicationSupportDirectory.appending(path: "subtitles").appending(path: SavedSubtitles.mark(other))
        try FileManager.default.createDirectory(at: hidden, withIntermediateDirectories: true)
        try data.write(to: hidden.appending(path: "Tiếng Anh · 7 · tên cũ.srt"))
        SavedSubtitles.bringOld(again: true)
        guard let moved = SavedSubtitles.list(other).first, moved.lastPathComponent == "Tiếng Anh · 7 · tên cũ.srt",
              !FileManager.default.fileExists(atPath: hidden.path(percentEncoded: false)) else { throw Wrong(text: "không dồn được phụ đề của bản trước") }
        try SavedSubtitles.remove(moved)
        let first = try SavedSubtitles.save(data, name: "ZZZQ-901 · SubtitleCat 5 · Tiếng Nhật", for: one)
        made.append(first)
        let viet = try SavedSubtitles.save(data, name: "ZZZQ-901 · SubtitleCat 6 · Tiếng Việt", for: one)
        made.append(viet)
        guard SavedSubtitles.list(one).first == viet || SavedSubtitles.list(one).count == 2, SavedSubtitles.list(same).first == viet else { throw Wrong(text: "bản cùng mã không nhận, hoặc tiếng Việt không đứng đầu") }
        guard SavedSubtitles.list(other).isEmpty else { throw Wrong(text: "nhận nhầm phụ đề của phim khác") }
        let label = SavedSubtitles.label(viet.lastPathComponent), old = SavedSubtitles.label("Tiếng Việt · 889 · ZZZQ-901 bản cũ.srt")
        guard label.title == "Tiếng Việt", label.detail == "SubtitleCat 6 · ZZZQ-901", old.title == "Tiếng Việt", old.detail == "SubtitleCat 889 · ZZZQ-901 bản cũ" else { throw Wrong(text: "tên hiện sai: \(label) \(old)") }
        do {
            _ = try SavedSubtitles.rename(first, to: "ZZZQ-901 · SubtitleCat 6 · Tiếng Việt")
            throw Wrong(text: "đổi trùng tên mà vẫn được")
        } catch is NasError {}
        SubtitleOffset.save(1500, one.id + "|saved:" + first.lastPathComponent)
        let renamed = try SavedSubtitles.rename(first, to: "tên không có mã / lạ")
        made[0] = renamed
        guard renamed.lastPathComponent == "tên không có mã - lạ.srt", SavedSubtitles.list(one).contains(renamed), !SavedSubtitles.list(same).contains(renamed) else { throw Wrong(text: "đổi tên xong phim không còn nhận: \(renamed.lastPathComponent)") }
        guard SubtitleOffset.load(one.id + "|saved:" + renamed.lastPathComponent) == 1500 else { throw Wrong(text: "đổi tên mất giờ đã chỉnh") }
        SubtitleOffset.save(0, one.id + "|saved:" + renamed.lastPathComponent)
        SavedSubtitles.tie(renamed, to: other)
        guard SavedSubtitles.list(other) == [renamed] else { throw Wrong(text: "chọn file cho phim khác mà không nhớ") }
        return "dồn file của bản trước, cất, nhận theo phim và theo mã, đổi tên giữ phim và giờ, chọn cho phim khác, xoá"
    }

    /// Các mảnh chữ theo đúng thứ tự máy chủ gửi: khúc gốc có giờ, rồi bản dịch của khúc đó.
    private func pairedLines() throws -> String {
        let glued = PairedLines.spaced("Hôm nọ này,người ta nói.Đúng vậy,v.v 1,5 phim")
        guard glued == "Hôm nọ này, người ta nói. Đúng vậy, v.v 1,5 phim" else { throw Wrong(text: "thiếu dấu cách: " + glued) }
        var lines = PairedLines(), out: [Cue] = []
        // Khúc 1: hai câu gốc, hai câu dịch.
        out += lines.hear("こんにちは。", 1000, 2000)
        out += lines.hear("元気ですか？", 2100, 3500)
        lines.translate("Xin chào. ", at: 0)
        guard lines.isTranslated, lines.isSettled else { throw Wrong(text: "chưa nhận bản dịch") }
        lines.translate("Em khoẻ không?", at: 0)
        // Khúc 2 bắt đầu thì khúc 1 xong. Hai câu gốc mà dịch gộp một câu.
        out += lines.hear("そうだね。", 5000, 6000)
        guard out.map(\.vi) == ["Xin chào.", "Em khoẻ không?"], out.map(\.start) == [1000, 2100] else { throw Wrong(text: "khúc 1 sai: \(out)") }
        out += lines.hear("行こう。", 6100, 7000)
        lines.translate("Ừ, mình đi thôi.", at: 0)
        // Khúc 3: câu bị cắt đôi, dịch cũng tới làm hai lần.
        out += lines.hear("今日は", 9000, 9600)
        guard out.count == 3, out[2].vi == "Ừ, mình đi thôi.", out[2].start == 5000, out[2].end == 7000 else { throw Wrong(text: "khúc 2 sai: \(out)") }
        lines.translate("Hôm nay ", at: 0)
        out += lines.hear("天気がいい。", 9700, 10_800)
        lines.translate("trời đẹp.", at: 0)
        out += lines.cut()
        guard out.count == 4, out[3].vi == "Hôm nay trời đẹp.", out[3].start == 9000, out[3].end == 10_800 else { throw Wrong(text: "khúc 3 sai: \(out)") }
        // Không có bản dịch thì vẫn giữ lời gốc; không có lời gốc thì vẫn hiện bản dịch; câu quá dài thì chia.
        out = lines.hear("ありがとうございます。", 20_000, 21_000) + lines.cut()
        guard out.count == 1, out[0].vi == nil, lines.start == nil else { throw Wrong(text: "thiếu bản dịch thì sai: \(out)") }
        lines.translate("Chỉ có bản dịch.", at: 30_000)
        out = lines.cut()
        guard out.first?.text == "Chỉ có bản dịch.", out.first?.start == 30_000 else { throw Wrong(text: "thiếu lời gốc thì sai: \(out)") }
        _ = lines.hear(String(repeating: "長い話です、", count: 9), 40_000, 60_000)
        let long = (1...40).map { "chữ\($0)" }.joined(separator: " ")
        lines.translate(long, at: 0)
        out = lines.cut()
        guard out.count > 1, out.compactMap(\.vi).joined(separator: " ") == long, out.first?.start == 40_000, out.last?.end == 60_000 else { throw Wrong(text: "chia câu dài sai: \(out)") }
        // Hiện ngay phần đã dịch dù khúc chưa xong, đúng câu của nó.
        lines = PairedLines()
        _ = lines.hear("一つ目。", 1000, 2000)
        _ = lines.hear("二つ目。", 2100, 3000)
        guard lines.draft("", at: 0).isEmpty else { throw Wrong(text: "chưa có bản dịch mà đã hiện") }
        lines.translate("Câu một.", at: 0)
        guard lines.isSettled, lines.isBehind, lines.draft("", at: 0).map(\.vi) == ["Câu một."], lines.draft(" Câu", at: 0).map(\.start) == [1000, 2100] else {
            throw Wrong(text: "hiện dở sai: \(lines.draft(" Câu", at: 0))")
        }
        lines.translate(" Câu hai.", at: 0)
        guard !lines.isBehind, lines.cut().map(\.start) == [1000, 2100] else { throw Wrong(text: "bản dịch tới chậm thì sai giờ") }
        // Máy chủ chỉ gửi bản dịch: vẫn phải tự ngắt câu.
        lines = PairedLines()
        out = []
        for i in 0..<4 {
            out += lines.translate(" Câu", at: Int64(i) * 3000)
            out += lines.translate(" \(i).", at: Int64(i) * 3000)
        }
        guard out.compactMap(\.vi) == ["Câu 0.", "Câu 1.", "Câu 2."], out.map(\.start) == [0, 3000, 6000] else { throw Wrong(text: "chỉ có bản dịch thì sai: \(out)") }
        return "đúng câu đúng giờ, hiện được câu dở, khúc bị cắt đôi ghép lại, câu dài chia dòng"
    }

    /// Máy chủ giả nói như máy chủ thật: nghe đúng tốc độ phim, tin nào cũng kèm chữ gốc chưa chốt của câu đang nói.
    private final class FakeRelay: @unchecked Sendable {
        private let queue = DispatchQueue(label: "relay")
        private let listener: NWListener
        /// "thật": mỗi tin một câu dịch có giờ, không nhãn, như máy chủ PikPak ngày 29/12. Hai kiểu kia để phòng.
        enum Style: String, CaseIterable { case real = "kiểu thật", both = "có lời gốc", noTime = "bản dịch không giờ" }
        private let style: Style
        private var link: NWConnection?
        private var timer: DispatchSourceTimer?
        private var began: Date?
        private var first: Int64 = -1, sentTo: Int64 = 0
        private var told = 0
        private(set) var hello = ""

        init(_ style: Style) throws {
            self.style = style
            let rules = NWParameters.tcp
            rules.defaultProtocolStack.applicationProtocols.insert(NWProtocolWebSocket.Options(), at: 0)
            listener = try NWListener(using: rules)
        }

        func start() async throws -> URL {
            listener.newConnectionHandler = { [weak self] link in
                guard let self else { return }
                self.link = link
                link.start(queue: queue)
                listen(link)
            }
            listener.start(queue: queue)
            for _ in 0..<50 {
                if let port = listener.port, port.rawValue > 0, let url = URL(string: "ws://127.0.0.1:\(port.rawValue)/") { return url }
                try await Task.sleep(for: .milliseconds(100))
            }
            throw Wrong(text: "không mở được máy chủ giả")
        }

        func stop() {
            queue.sync { timer?.cancel(); link?.cancel(); listener.cancel() }
        }

        private func listen(_ link: NWConnection) {
            link.receiveMessage { [weak self] data, context, _, error in
                guard let self, error == nil else { return }
                let kind = (context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata)?.opcode
                if kind == .text, let data, hello.isEmpty { hello = String(decoding: data, as: UTF8.self) }
                if kind == .binary, let data, data.count > 2 {
                    let bytes = [UInt8](data), size = Int(bytes[0]) << 8 | Int(bytes[1])
                    let head = try? JSONSerialization.jsonObject(with: Data(bytes[2..<min(bytes.count, 2 + size)])) as? [String: Any]
                    let at = (head?["position_ms"] as? NSNumber)?.int64Value ?? 0
                    if first < 0 { first = at; begin() }
                    sentTo = at + Int64((bytes.count - 2 - size) / 32)
                }
                listen(link)
            }
        }

        private func begin() {
            began = Date()
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + 0.2, repeating: 0.2)
            timer.setEventHandler { [weak self] in self?.tick() }
            timer.resume()
            self.timer = timer
        }

        /// Câu thứ i nói từ 3000·i tới 3000·i + 2700; chốt sau 0,3 giây, dịch tới làm hai mảnh sau đó nữa.
        private func tick() {
            guard let began else { return }
            let heard = min(sentTo, first + Int64(Date().timeIntervalSince(began) * 1000))
            var tokens: [[String: Any]] = []
            while true {
                let i = Int64(told / 3), start = i * 3000
                let due = [start + 3000, start + 3400, start + 3800][told % 3]
                guard heard >= due else { break }
                if style == .real {
                    if told % 3 == 2 {
                        let words = ["Đây", " là", " câu", " \(i)."]
                        send(words.enumerated().map { ["text": $1, "is_final": true, "language": "vi", "start_ms": start + Int64($0) * 600, "end_ms": start + Int64($0) * 600 + 600] })
                    }
                    told += 1
                    continue
                }
                switch told % 3 {
                case 0: if style == .both { tokens.append(["text": "第\(i)の文です。", "is_final": true, "translation_status": "original", "language": "ja", "start_ms": start, "end_ms": start + 2700]) }
                case 1: tokens.append(["text": " Đây là", "is_final": true, "translation_status": "translation", "language": "vi"])
                default: tokens.append(["text": " câu \(i).", "is_final": true, "translation_status": "translation", "language": "vi"])
                }
                told += 1
            }
            if style == .both { tokens.append(["text": "えっと", "is_final": false, "translation_status": "original", "language": "ja", "start_ms": heard - 300, "end_ms": heard]) }
            send(tokens)
        }

        private func send(_ tokens: [[String: Any]]) {
            guard let link, !tokens.isEmpty, let data = try? JSONSerialization.data(withJSONObject: ["type": "tokens", "tokens": tokens]) else { return }
            let context = NWConnection.ContentContext(identifier: "t", metadata: [NWProtocolWebSocket.Metadata(opcode: .text)])
            link.send(content: data, contentContext: context, isComplete: true, completion: .contentProcessed { _ in })
        }
    }

    /// Đúng đường thật: đọc tiếng một phim, gửi qua websocket, chữ về phải lên hình ngay dù phim nói không ngừng.
    private func pikPakLive() async throws -> String {
        guard let mp4 = URL(string: "http://127.0.0.1:8090/chirp.mp4") else { return "" }
        var out: [String] = []
        for style in FakeRelay.Style.allCases {
            let relay = try FakeRelay(style)
            let socket = try await relay.start()
            defer { relay.stop() }
            let film = HeardFilm(.pikpakVi, film: "thu-\(UUID())", track: nil, voice: {
                PikPakVoice(socket: socket, token: "thu", gcid: "0", fileId: "0", quota: "")
            }, source: { HeardFilm.Sound(link: PlayLink(url: mp4)) })
            defer { film.close() }
            let began = Date()
            var draftAt = 0.0, readyAt = 0.0, lineAt = 0.0, behind = 0.0
            while Date().timeIntervalSince(began) < 28 {
                let now = Date().timeIntervalSince(began)
                film.follow(readyAt > 0 ? Int64((now - readyAt) * 1000) : 0, of: 130_000)
                if let problem = film.problem { throw Wrong(text: problem) }
                if draftAt == 0, !film.draft.isEmpty || !film.lines.isEmpty { draftAt = now }
                if lineAt == 0, !film.lines.isEmpty { lineAt = now }
                if readyAt == 0, film.ready(from: 0) >= 2500 || film.hasWords(after: 0) { readyAt = now }
                if draftAt > 0 { behind = max(behind, now - draftAt - Double(film.ready(from: 0)) / 1000) }
                try await Task.sleep(for: .milliseconds(50))
            }
            if style == .real {
                // Tạm dừng phim: sau 20 giây phải ngắt với máy chủ, chạy lại thì nối lại.
                let place = Int64((28 - readyAt) * 1000)
                for _ in 0..<110 { film.follow(place, of: 130_000); try await Task.sleep(for: .milliseconds(200)) }
                guard !film.isReading else { throw Wrong(text: "phim đứng lâu mà vẫn nối với máy chủ") }
                for i in 1..<5 { film.follow(place + Int64(i) * 200, of: 130_000); try await Task.sleep(for: .milliseconds(200)) }
                guard film.isReading, film.problem == nil else { throw Wrong(text: "phim chạy lại mà không nghe tiếp") }
            }
            let said = film.lines.compactMap(\.vi), name = style.rawValue
            guard relay.hello.contains("\"target_language\":\"vi\"") else { throw Wrong(text: "không xin dịch: \(relay.hello)") }
            guard draftAt > 0, readyAt > 0, readyAt < draftAt + 4, said.count >= 6, said == said.indices.map({ "Đây là câu \($0)." }) else {
                throw Wrong(text: "\(name): nháp \(draftAt), đủ \(readyAt), xong câu \(lineAt), \(said.count) câu: \(said.prefix(5)) | " + PikPakTrace.shared.text())
            }
            if style != .noTime, let bad = film.lines.enumerated().first(where: { abs($1.start - Int64($0) * 3000) > 300 }) { throw Wrong(text: "\(name): câu \(bad.offset) sai giờ \(bad.element.start)") }
            out.append(String(format: "\(name): chữ đầu sau %.1f giây, đủ để phát sau %.1f, \(said.count) câu trong 28 giây, trễ nhất %.1f", draftAt, readyAt, behind))
        }
        return out.joined(separator: "; ") + " | " + PikPakTrace.shared.text().replacingOccurrences(of: "\n", with: " · ")
    }

    private func compareSubtitles() async throws -> String {
        let film = PlayItem(source: .local, fileId: "thu/ZZZQ-903.mp4", folderId: "", name: "ZZZQ-903.mp4")
        let model = SubtitleModel(catalog: Catalog(pikpak: PikPakModel(), nas: NasModel()), translators: Translators())
        defer {
            model.close()
            SavedSubtitles.list(film).forEach { try? SavedSubtitles.remove($0) }
        }
        model.open(for: film, folder: [])
        try model.add(Data(Self.srtA.utf8), name: "ZZZQ-903 · SubtitleCat 1 · Tiếng Việt", for: film)
        try model.add(Data(Self.srtB.utf8), name: "ZZZQ-903 · SubtitleCat 2 · Tiếng Việt", for: film)
        func wait(_ what: String, _ ok: () -> Bool) async throws {
            for _ in 0..<50 {
                model.show(at: 5000)
                if ok() { return }
                try await Task.sleep(for: .milliseconds(100))
            }
            throw Wrong(text: "\(what): A “\(model.original)” B “\(model.secondText)”")
        }
        try await wait("mở bản 2") { model.original.hasPrefix("Bản thứ hai") && model.secondText.isEmpty }
        model.toggleCompare()
        try await wait("so sánh") { model.original.hasPrefix("Bản thứ hai") && model.secondText.hasPrefix("Bản thứ nhất") }
        model.swap()
        try await wait("đổi chỗ") { model.original.hasPrefix("Bản thứ nhất") && model.secondText.hasPrefix("Bản thứ hai") }
        try model.add(Data(Self.srtB.replacingOccurrences(of: "thứ hai", with: "thứ ba").utf8), name: "ZZZQ-903 · SubtitleCat 3 · Tiếng Anh", for: film)
        try await wait("tải thêm lúc so sánh") { model.original.hasPrefix("Bản thứ nhất") && model.secondText.hasPrefix("Bản thứ ba") }
        model.toggleCompare()
        try await wait("thôi so sánh") { model.original.hasPrefix("Bản thứ nhất") && model.secondText.isEmpty && !model.isComparing }
        return "bật, đổi chỗ, thêm bản mới vào chỗ B, tắt đều đúng"
    }

    private func versions() throws -> String {
        func film(_ name: String, _ size: Int64) -> LibraryEntry { LibraryEntry(NasFile(name: name, path: name, isFolder: false, size: size, modified: nil), server: nil) }
        let files = [film("ZZZQ-001.mp4", 10), film("phim nha.mp4", 5), film("zzzq-001 4K.mkv", 90), film("ZZZQ-002.mp4", 7)]
        let all = FilmGroup.make(files, groups: true)
        guard all.map(\.versions.count) == [2, 1, 1], all[0].main.size == 90, FilmGroup.make(files, groups: false).count == 4 else { throw Wrong(text: "gom sai: \(all.map(\.versions.count))") }
        return "gom 2 bản, bản nặng đứng trước"
    }

    /// Máy chủ giả: mỗi vé tải được một số mẩu rồi trả 404, xin lại danh sách thì có vé mới.
    private actor Tickets {
        private var left: [String: Int] = [:]
        private(set) var served = 0
        private var count = 0
        let limit: Int
        let gone: Set<Int>
        /// Mẩu chia hết cho ba bị trả 404 bao nhiêu lần đầu, như kho phim lúc có lúc không.
        let moody: Int
        private var asked: [Int: Int] = [:]
        init(limit: Int, gone: Set<Int> = [], moody: Int = 0) { self.limit = limit; self.gone = gone; self.moody = moody }

        static let pieces = 60
        static func body(_ film: String, _ i: Int) -> Data { Data(String(repeating: "\(film)-\(i);", count: 400).utf8) }
        static func whole(_ film: String, without gone: Set<Int> = []) -> Data {
            (0..<pieces).filter { !gone.contains($0) }.reduce(into: Data()) { $0.append(body(film, $1)) }
        }

        /// `/phim/list.m3u8` hoặc `/phim/<vé>/<số>`.
        func answer(_ path: String) -> LocalServer.Answer {
            let parts = path.split(separator: "/").map(String.init)
            guard parts.count >= 2 else { return LocalServer.Answer(status: 404) }
            if parts[1] == "list.m3u8" {
                count += 1
                left["v\(count)"] = limit
                let lines = (0..<Self.pieces).map { "#EXTINF:4,\nv\(count)/\($0)\n" }.joined()
                return LocalServer.Answer(type: "application/vnd.apple.mpegurl",
                                          body: Data(("#EXTM3U\n#EXT-X-TARGETDURATION:4\n" + lines + "#EXT-X-ENDLIST\n").utf8))
            }
            guard parts.count == 3, let i = Int(parts[2]), !gone.contains(i), let more = left[parts[1]], more > 0 else {
                return LocalServer.Answer(status: 404)
            }
            if i % 3 == 0 {
                asked[i, default: 0] += 1
                if asked[i, default: 0] <= moody { return LocalServer.Answer(status: 404) }
            }
            left[parts[1]] = more - 1
            served += 1
            return LocalServer.Answer(type: "video/mp2t", body: Self.body(parts[0], i))
        }
    }

    /// Link hết hạn, thiếu mẩu, tải tiếp bằng link mới, và link mới hoá ra là phim khác.
    private func brokenHLS() async throws -> String {
        func get(_ tickets: Tickets, _ film: String, _ folder: URL, copied: Bool = false) async throws -> HLSDownload.Result {
            let server = LocalServer { await tickets.answer($0) }
            defer { withExtendedLifetime(server) {} }
            let port = try await server.start()
            guard var url = URL(string: "http://127.0.0.1:\(port)/\(film)/list.m3u8") else { throw Wrong(text: "link hỏng") }
            if copied {
                // Danh sách chép từ trang: không hỏi lại máy chủ được.
                let text = String(decoding: await tickets.answer("/\(film)/list.m3u8").body, as: UTF8.self)
                    .replacingOccurrences(of: "\nv", with: "\nhttp://127.0.0.1:\(port)/\(film)/v")
                guard let copy = SavedPlaylist.save(text) else { throw Wrong(text: "không ghi được danh sách") }
                url = copy
            }
            return try await HLSDownload.run(url, audio: nil, headers: [:], folder: folder, meter: DownloadMeter())
        }
        let usual = HLSDownload.rounds
        HLSDownload.rounds = [0.3, 0.3, 0.3]
        defer { HLSDownload.rounds = usual }
        let moody = try await get(Tickets(limit: 999, moody: 3), "a", try folder("dut-e"))
        guard try Data(contentsOf: moody.file) == Tickets.whole("a"), moody.missing == 0 else { throw Wrong(text: "404 lúc có lúc không: thiếu \(moody.missing)") }
        let renewed = try await get(Tickets(limit: 25), "a", try folder("dut-a"))
        guard try Data(contentsOf: renewed.file) == Tickets.whole("a"), renewed.missing == 0 else { throw Wrong(text: "tự xin link mới: sai nội dung") }

        let holes = try await get(Tickets(limit: 999, gone: [7]), "a", try folder("dut-b"))
        guard try Data(contentsOf: holes.file) == Tickets.whole("a", without: [7]), holes.missing == 1 else {
            throw Wrong(text: "thiếu một mẩu: báo thiếu \(holes.missing)")
        }

        let half = try folder("dut-c"), other = try folder("dut-d")
        for place in [half, other] {
            do {
                _ = try await get(Tickets(limit: 25), "a", place, copied: true)
                throw Wrong(text: "link hết hạn mà vẫn báo xong")
            } catch let error as DownloadRefused where error.isGone {}
        }
        let fresh = Tickets(limit: 999)
        let rest = try await get(fresh, "a", half, copied: true)
        let served = await fresh.served
        guard try Data(contentsOf: rest.file) == Tickets.whole("a"), served < 45 else { throw Wrong(text: "tải tiếp bằng link mới: xin \(served) mẩu") }
        let changed = try await get(Tickets(limit: 999), "b", other, copied: true)
        guard try Data(contentsOf: changed.file) == Tickets.whole("b") else { throw Wrong(text: "phim khác bị trộn vào") }
        return "đợi được mẩu 404 lúc có lúc không, tự lấy link mới, bỏ qua mẩu thiếu, tải tiếp chỉ xin \(served)/60 mẩu"
    }

    /// Đọc từ giữa phim bằng nhiều kiểu file; tần số của tiếng thử cho biết giây thật.
    /// Giả một phim 4 Mb/s trên đường truyền 10 Mb/s, chờ 80 mili giây mỗi lần hỏi: từ lúc mở tới mẩu tiếng đầu mất bao lâu.
    private func soundStartsFast() async throws -> String {
        guard let url = URL(string: "http://127.0.0.1:8090/chirp.mp4") else { return "" }
        let film = try await URLSession.shared.data(from: url).0
        let length = 90.0, link = PlayLink(url: url)
        let log = Asked()
        let read: SoundStart.Read = { span in
            // Tính theo phần phim phải tải, như thể mỗi giây phim nặng 4 Mb.
            let share = Double(span.upperBound - span.lowerBound + 1) / Double(film.count)
            await log.add(share * length)
            try await Task.sleep(for: .seconds(0.08 + min(3.2, share * length * 0.4)))
            let end = min(Int(span.upperBound) + 1, film.count)
            return Int(span.lowerBound) < end ? film.subdata(in: Int(span.lowerBound)..<end) : Data()
        }
        let start = await SoundStart.find(link, wanted: 30_000, isHLS: false, read: read)
        guard start.link != nil else { throw Wrong(text: "không cắt được phần tiếng") }
        await log.clear()
        let began = Date(), sound = try SoundReader(start.link ?? link, start: start, track: nil)
        defer { sound.stop() }
        func wait(_ to: Int64) async throws -> Double {
            while Date().timeIntervalSince(began) < 25 {
                sound.check()
                let at = await Task.detached { () -> Int64 in
                    var out = [Int16](repeating: 0, count: 3200)
                    let got = sound.read(&out)
                    return got.count > 0 ? got.at : -1
                }.value
                if at >= to { return Date().timeIntervalSince(began) }
            }
            throw Wrong(text: "chờ mãi không tới giây \(to / 1000); đã hỏi \(await log.text)")
        }
        // Mục lục nặng xin bốn khúc một lúc: ghép lại phải y nguyên.
        let table = (0..<2_500_001).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ $0 >> 9) }
        func box(_ type: String, _ body: [UInt8]) -> [UInt8] {
            let size = UInt32(body.count + 8)
            return [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: size >> $0) } + Array(type.utf8) + body
        }
        let whole = Data(box("ftyp", [UInt8](repeating: 1, count: 16)) + box("mdat", [UInt8](repeating: 7, count: 90_000)) + box("moov", table))
        let asks = Asked()
        let got = try await MP4Index.read({ span in
            await asks.add(1)
            return whole.subdata(in: Int(span.lowerBound)..<min(whole.count, Int(span.upperBound) + 1))
        }, isWide: true)
        guard got == table else { throw Wrong(text: "mục lục ghép từ bốn khúc bị sai") }
        let first = try await wait(0), later = try await wait(start.base + 15_000)
        let asked = await log.text
        guard first < 2.5 else { throw Wrong(text: "tiếng đầu sau \(String(format: "%.1f", first)) giây; hỏi \(asked)") }
        return "tiếng đầu sau \(String(format: "%.1f", first)) giây, đủ 15 giây tiếng sau \(String(format: "%.1f", later)) giây; các khúc (giây phim): \(asked)"
    }

    private actor Asked {
        private var list: [Double] = []
        func add(_ x: Double) { list.append(x) }
        func clear() { list = [] }
        var text: String { list.prefix(8).map { String(format: "%.1f", $0) }.joined(separator: ", ") }
    }

    private func soundTimes() async throws -> String {
        let site = "http://127.0.0.1:8090/"
        guard let mp4 = URL(string: site + "chirp.mp4"), let mkv = URL(string: site + "chirp.mkv"), let hls = URL(string: site + "chirp.m3u8") else { return "" }
        let spot = URL.temporaryDirectory.appending(path: "chirp.mp4")
        try await URLSession.shared.data(from: mp4).0.write(to: spot)
        let proxied = try await HLSProxy.shared.open(hls, headers: [:])
        defer { Task { await HLSProxy.shared.close() } }
        var out: [String] = [], bad: [String] = []
        for (name, url, isHLS) in [("mp4 trên máy", spot, false), ("mp4 qua mạng", mp4, false), ("mkv qua mạng", mkv, false), ("HLS", proxied, true)] {
            for wanted: Int64 in [0, 60_000] {
                let link = PlayLink(url: url)
                let start = await SoundStart.find(link, wanted: wanted, isHLS: isHLS, read: nil)
                let sound = try SoundReader(start.link ?? link, start: start, track: nil)
                defer { sound.stop() }
                var worst = 0.0, checked = 0, last: Int64 = 0
                let limit = Date().addingTimeInterval(12)
                while checked < 100 && Date() < limit {
                    sound.check()
                    // Mỗi lần VLC đưa có khi chỉ một gói nhỏ: gom đủ 0,2 giây mới đo.
                    let (n, at, heard) = await Task.detached { () -> (Int, Int64, [Int16]) in
                        var all: [Int16] = [], first: Int64 = 0
                        while all.count < 3200 {
                            var mine = [Int16](repeating: 0, count: 3200 - all.count)
                            let got = sound.read(&mine)
                            if got.count == 0 { break }
                            if all.isEmpty { first = got.at }
                            all += mine.prefix(got.count)
                        }
                        return (all.count, first, all)
                    }.value
                    if n == 0 { if sound.isOver { break }; continue }
                    guard n == 3200, let hz = Self.pitch(heard) else { continue }
                    let real = (hz - 300) / 10 * 1000, meant = Double(at) + 100
                    checked += 1
                    last = at
                    if checked > 2, abs(real - meant) > abs(worst) { worst = real - meant }
                }
                guard checked > 50, abs(worst) < 350, start.base <= wanted, wanted - start.base < 14_000 else {
                    bad.append(sound.stateText + " ·\(name) từ \(wanted): bắt đầu \(start.base), \(checked) khúc, lệch \(Int(worst)) ms, tới \(last)")
                    continue
                }
                if wanted > 0 { out.append("\(name) lệch \(Int(worst)) ms") }
            }
        }
        guard bad.isEmpty else { throw Wrong(text: bad.joined(separator: " | ") + " | đúng: " + out.joined(separator: ", ")) }
        return out.joined(separator: ", ")
    }

    private static func pitch(_ x: [Int16]) -> Double? {
        var first = -1.0, last = 0.0, count = 0
        for i in 1..<x.count where x[i - 1] < 0 && x[i] >= 0 {
            let place = Double(i - 1) + Double(-Int(x[i - 1])) / Double(Int(x[i]) - Int(x[i - 1]))
            if first < 0 { first = place }
            last = place
            count += 1
        }
        return count > 10 ? Double(count - 1) * 16_000 / (last - first) : nil
    }

    /// Gửi dần một file như lúc xem phim Telegram: có Range, không Range, bỏ giữa chừng.
    private func streaming() async throws -> String {
        let data = Data((0..<3_000_000).map { UInt8(truncatingIfNeeded: $0 &* 7 &+ $0 >> 9) })
        let server = LocalServer { _ in
            var reply = LocalServer.Answer(type: "video/mp4")
            reply.stream = LocalServer.Stream(size: Int64(data.count), read: { place, most in
                try await Task.sleep(for: .milliseconds(5))
                return data.subdata(in: Int(place)..<min(data.count, Int(place) + min(most, 100_000)))
            })
            return reply
        }
        let port = try await server.start()
        guard let url = URL(string: "http://127.0.0.1:\(port)/phim.mp4") else { return "" }
        let whole = try await URLSession.shared.data(from: url).0
        guard whole == data else { throw Wrong(text: "cả file: \(whole.count) byte") }
        for (range, want) in [("bytes=2500000-", 2_500_000..<3_000_000), ("bytes=10-1000009", 10..<1_000_010)] {
            var request = URLRequest(url: url)
            request.setValue(range, forHTTPHeaderField: "Range")
            let (part, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 206, part == data.subdata(in: want) else { throw Wrong(text: "\(range): \(part.count) byte") }
        }
        return "đúng từng byte"
    }

    private func speechText() throws -> String {
        guard SpeechText.joinCJK("今天 天气 很好") == "今天天气很好", SpeechText.joinCJK("안녕 하세요") == "안녕 하세요",
              SpeechText.joinCJK("I am 中 国 人 ok") == "I am 中国人 ok" else { throw Wrong(text: "nối chữ sai: " + SpeechText.joinCJK("I am 中 国 人 ok")) }
        guard SpeechText.sentenceCase("XIN CHÀO  ĐỨC") == "Xin chào đức" else { throw Wrong(text: SpeechText.sentenceCase("XIN CHÀO  ĐỨC")) }
        let cues = SpeechText.cues("This is a rather long sentence, and it should be cut into two or three parts for reading.", from: 1000, to: 7000)
        guard cues.count > 1, cues.first?.start == 1000, cues.last?.end == 7000, SpeechText.cues(" .。 ", from: 0, to: 1).isEmpty else { throw Wrong(text: "chia câu sai: \(cues)") }
        guard SpeechText.isNoise("The.", in: "auto"), SpeechText.isNoise("う。", in: "ja"), SpeechText.isNoise("Yeah.", in: "ja"),
              !SpeechText.isNoise("Yes.", in: "auto"), !SpeechText.isNoise("はい。", in: "ja"), !SpeechText.isNoise("好", in: "zh"),
              !SpeechText.isNoise("네.", in: "ko") else { throw Wrong(text: "lọc chữ bịa sai") }
        return "\(cues.count) phần"
    }

    private func hearFilm() async throws -> String {
        guard let url = URL(string: "http://127.0.0.1:8090/noi.m4a") else { return "" }
        let film = HeardFilm(.foreign, film: "thu-\(UUID())", track: nil) { HeardFilm.Sound(link: PlayLink(url: url)) }
        defer { film.close() }
        let length = Int64(try await AVURLAsset(url: url).load(.duration).seconds * 1000)
        let begin = Date()
        while !film.isFinished {
            film.follow(0, of: length)
            if let problem = film.problem { throw Wrong(text: problem) }
            try await Task.sleep(for: .milliseconds(300))
        }
        let took = Date().timeIntervalSince(begin)
        let text = film.lines.map(\.text).joined(separator: " ").lowercased()
        let missing = ["morning", "harbor", "container", "umbrella", "coffee", "garden", "bridge", "captain"].filter { !text.contains($0) }
        guard missing.count <= 1, let first = film.lines.first, abs(first.start - 5000) < 700 else {
            throw Wrong(text: "thiếu \(missing), câu đầu ở \(film.lines.first?.start ?? -1): \(text.prefix(300))")
        }
        guard film.language == "en" else { throw Wrong(text: "nhận ra tiếng: “\(film.language)”") }
        return "\(film.lines.count) câu trong \(length / 1000) giây tiếng, mất \(Int(took)) giây, câu đầu ở \(first.start) ms: “\(first.text)”"
    }

    /// Mở phim thật trong trình phát, bật AI, chờ chữ, tua, rồi mở lại xem có nhớ.
    private func playWithAI() async throws -> String {
        guard let url = URL(string: "http://127.0.0.1:8090/noi.m4a") else { return "" }
        try await URLSession.shared.data(from: url).0.write(to: LocalFiles.url("noi.mp4"))
        let catalog = Catalog(pikpak: PikPakModel(), nas: NasModel())
        let item = PlayItem(source: .local, fileId: "noi.mp4", folderId: "", name: "noi.mp4")
        func open() -> PlayerModel {
            let model = PlayerModel(item: item, folder: [], history: WatchHistory(), catalog: catalog,
                                    subtitles: SubtitleModel(catalog: catalog, translators: Translators()))
            model.begin()
            return model
        }
        // Dừng lúc phim đang đứng chờ chữ: phải đứng yên, không tự chạy khi có chữ; đóng màn khác thì chạy lại.
        try? FileManager.default.removeItem(at: LocalFiles.url("noi-2.mp4"))
        try FileManager.default.copyItem(at: LocalFiles.url("noi.mp4"), to: LocalFiles.url("noi-2.mp4"))
        let still = PlayerModel(item: PlayItem(source: .local, fileId: "noi-2.mp4", folderId: "", name: "noi-2.mp4"), folder: [], history: WatchHistory(), catalog: catalog,
                                subtitles: SubtitleModel(catalog: catalog, translators: Translators()))
        still.begin()
        still.hearFilm(.foreign)
        while still.waiting == nil {
            if let error = still.error ?? still.subtitles.heard?.problem { throw Wrong(text: error) }
            try await Task.sleep(for: .milliseconds(20))
        }
        let goesOn = still.rest()
        for _ in 0..<30 {
            guard goesOn, still.waiting == nil, !still.isPlaying else { throw Wrong(text: "bấm dừng lúc chờ chữ mà phim vẫn chờ hoặc tự chạy") }
            try await Task.sleep(for: .milliseconds(100))
        }
        still.endRest()
        guard still.isPlaying else { throw Wrong(text: "đóng màn khác mà phim không chạy lại") }
        still.close()

        let first = open()
        first.hearFilm(.foreign)
        var waited = false
        while first.subtitles.original.isEmpty {
            if first.waiting != nil { waited = true }
            if let error = first.error ?? first.subtitles.heard?.problem { throw Wrong(text: error) }
            try await Task.sleep(for: .milliseconds(50))
        }
        let shown = first.subtitles.original, at = first.position
        guard waited else { throw Wrong(text: "không đứng chờ chữ") }
        guard abs(at - 5000) < 1500 else { throw Wrong(text: "câu đầu “\(shown)” hiện ở \(at) ms") }
        first.seek(to: 40_000)
        try await Task.sleep(for: .milliseconds(300))
        while first.subtitles.original.isEmpty || !first.isPlaying { try await Task.sleep(for: .milliseconds(50)) }
        let after = first.subtitles.original, note = first.subtitles.note ?? ""
        while first.subtitles.heard?.isFinished != true { try await Task.sleep(for: .milliseconds(200)) }
        first.close()
        guard HeardFilm.known(item.id)?.kind == .foreign else { throw Wrong(text: "không nhớ phim đã nghe") }
        let again = open()
        defer { again.close() }
        guard again.subtitles.heard?.isFinished == true || (again.subtitles.heard?.lines.count ?? 0) > 10 else { throw Wrong(text: "mở lại không có sẵn chữ") }
        return "“\(shown)” hiện ở \(at) ms, sau tua: “\(after)”, mở lại có sẵn, lời báo: \(note)"
    }

    /// Tiếng đọc ngầm có tới tận cuối phim không.
    private func soundEnd() async throws -> String {
        var out: [String] = [], bad = false
        for name in ["vi.m4a", "chirp.mp4", "chirp.mkv"] {
            guard let url = URL(string: "http://127.0.0.1:8090/" + name) else { continue }
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { continue }
            let file = try folder("cuoi").appending(path: name)
            try data.write(to: file)
            let known = (try? await AVURLAsset(url: file).load(.duration).seconds) ?? 0
            for (place, link) in [("mạng", url), ("máy", file)] {
                let sound = try SoundReader(PlayLink(url: link), start: SoundStart(), track: nil)
                defer { sound.stop() }
                let started = Date()
                let (count, last, told) = await withCheckedContinuation { (done: CheckedContinuation<(Int, Int64, Bool), Never>) in
                    let timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in MainActor.assumeIsolated { sound.check() } }
                    Thread.detachNewThread {
                        var buffer = [Int16](repeating: 0, count: 3200), total = 0, end: Int64 = 0, heard = Date(), told = false
                        while true {
                            let (n, at) = sound.read(&buffer)
                            if n > 0 { total += n; end = at + Int64(n) / 16; heard = Date() } else if sound.isOver { told = true; break }
                            if Date().timeIntervalSince(heard) > 8 { break }
                        }
                        let result = (total, end, told)
                        DispatchQueue.main.async { timer.invalidate(); done.resume(returning: result) }
                    }
                }
                let length = known > 0 ? known : 130.06
                if Double(count) / 16_000 < length - 0.6 { bad = true }
                out.append(String(format: "%@ %@ %.2f/%.2f (mốc %.2f), %@ sau %.1f giây, VLC: %@", name, place, Double(count) / 16_000, length, Double(last) / 1000,
                                  told ? "báo hết" : "KHÔNG báo hết", Date().timeIntervalSince(started), sound.stateText))
            }
        }
        if bad { throw Wrong(text: out.joined(separator: ", ")) }
        return out.joined(separator: ", ")
    }

    private func translatorChoice() async throws -> String {
        typealias Model = GeminiClient.Model
        func model(_ id: String, _ perDay: Int) -> Model { Model(id: id, label: id, perMinute: 5, perDay: perDay) }
        // Thứ tự bản cũ đã lưu trên máy.
        let chain = GeminiClient.ranked([model("gemini-3.8-flash", 20), model("gemini-3.6-flash", 20), model("gemini-3-flash-preview", 20), model("gemma-4-26b-a4b-it", 14_400),
                                         model("gemma-4-31b-it", 14_400), model("gemini-3.5-flash-lite", 500), model("gemini-3.1-flash-lite", 500), model("gemini-helium", 20), model("gemini-4-hydrogen", 20)])
        let order = ["gemini-4-hydrogen", "gemini-3-flash-preview", "gemini-helium", "gemini-3.8-flash", "gemini-3.1-flash-lite", "gemini-3.5-flash-lite", "gemma-4-31b-it", "gemma-4-26b-a4b-it", "gemini-3.6-flash"]
        guard chain.map(\.id) == order else { throw Wrong(text: "xếp sai: \(chain.map(\.id))") }
        /// Lần lượt cho từng mô hình hết lượt, ghi lại thứ tự được chọn.
        func turns(_ lines: Int) -> [String] {
            var usage = GeminiClient.Usage(), out: [String] = []
            while let next = GeminiClient.pick(chain, lines: lines, usage: usage, resting: [:]) {
                out.append(next.id)
                usage.calls[next.id] = next.perDay
            }
            return out
        }
        guard turns(50) == order else { throw Wrong(text: "đoạn dài sai thứ tự: \(turns(50))") }
        guard turns(20) == ["gemini-3.1-flash-lite", "gemini-3.5-flash-lite", "gemini-4-hydrogen", "gemini-3-flash-preview", "gemini-helium", "gemini-3.8-flash", "gemini-3.6-flash", "gemma-4-31b-it", "gemma-4-26b-a4b-it"] else {
            throw Wrong(text: "đoạn ngắn sai thứ tự: \(turns(20))")
        }
        var rest = Dictionary(uniqueKeysWithValues: order.map { ($0, Date.distantFuture) })
        rest["gemini-helium"] = Date().addingTimeInterval(30)
        guard GeminiClient.pick(chain, lines: 50, usage: .init(), resting: rest)?.id == "gemini-helium" else { throw Wrong(text: "mọi mô hình nghỉ thì phải lấy cái sắp xong") }
        func level(_ id: String) -> String { GeminiClient.thinking(id)?["thinkingLevel"] as? String ?? "" }
        guard ["gemini-3.8-flash", "gemini-4-hydrogen"].allSatisfy({ level($0) == "low" }),
              ["gemini-3.5-flash-lite", "gemini-3.6-flash", "gemini-3-flash-preview", "gemini-helium", "gemma-4-31b-it"].allSatisfy({ level($0) == "minimal" }) else { throw Wrong(text: "mức suy nghĩ sai") }

        // Chỉ đổi bộ khi hết lượt ngày hoặc hỏng khoá.
        for (error, moves) in [(TranslateError(text: "hết lượt", exhausted: true), true), (TranslateError(text: "sai khoá", badKey: true), true), (TranslateError(text: "quá tải"), false)] {
            var asked: [Translators.Engine] = []
            let got = try? await Translators.firstWorking([.gemini, .groq]) { engine in
                asked.append(engine)
                if engine == .gemini { throw error }
                return ["chào"]
            }
            guard (got?.engine == .groq) == moves, asked.count == (moves ? 2 : 1) else { throw Wrong(text: "“\(error.text)” mà gọi \(asked)") }
        }
        return "chín mô hình đúng thứ tự, chỉ sang bộ kia khi hết lượt hoặc hỏng khoá"
    }

    /// Máy chủ Google giả: mỗi mô hình hỏng một kiểu như lần gọi thật 24/12.
    private actor FakeGoogle {
        private(set) var calls: [String] = []
        private(set) var lists = 0
        var isBlocked = false

        func block() { isBlocked = true }

        func answer(_ path: String) async throws -> LocalServer.Answer {
            func json(_ value: Any, _ status: Int = 200) -> LocalServer.Answer {
                LocalServer.Answer(status: status, type: "application/json", body: (try? JSONSerialization.data(withJSONObject: value)) ?? Data())
            }
            func said(_ ids: Range<Int>) -> LocalServer.Answer {
                let text = "[" + ids.map { "{\"i\":\($0),\"t\":\"câu \($0)\"}" }.joined(separator: ",") + "]"
                return json(["candidates": [["content": ["parts": [["text": "nghĩ", "thought": true], ["text": text]]]]]])
            }
            guard path.contains(":generateContent") else {
                lists += 1
                let names = ["gemini-4-hydrogen", "gemini-3-flash-preview", "gemini-helium", "gemini-3.8-flash", "gemini-3.1-flash-lite", "gemma-4-31b-it", "gemini-3.8-flash-tts"]
                return json(["models": names.map { ["name": "models/" + $0, "displayName": $0, "supportedGenerationMethods": ["generateContent"]] as [String: Any] }])
            }
            let id = String(path.split(separator: "/").last?.split(separator: ":").first ?? "")
            calls.append(id)
            if isBlocked { return json(["candidates": [["finishReason": "PROHIBITED_CONTENT"]]]) }
            switch id {
            case "gemini-4-hydrogen":
                try await Task.sleep(for: .seconds(20)) // im lặng
                return said(0..<30)
            case "gemini-3-flash-preview": return json(["error": ["code": 503, "message": "overloaded", "status": "UNAVAILABLE"]], 503)
            case "gemini-helium": return said(0..<5) // thiếu gần hết
            case "gemini-3.8-flash": return json(["error": ["code": 429, "message": "limit: 0, PerDay", "status": "RESOURCE_EXHAUSTED"]], 429)
            default: return said(0..<30)
            }
        }
    }

    private func geminiTroubles() async throws -> String {
        let google = FakeGoogle()
        let server = LocalServer { try await google.answer($0) }
        defer { withExtendedLifetime(server) {} }
        let port = try await server.start()
        let name = "thu-gemini-\(UUID())"
        guard let store = UserDefaults(suiteName: name) else { return "" }
        defer { store.removePersistentDomain(forName: name) }
        // Danh sách do bản cũ lưu, chưa có Helium và Gemma.
        store.set(try JSONEncoder().encode([GeminiClient.Model(id: "gemini-3.8-flash", label: "Gemini 3.8 Flash", perMinute: 5, perDay: 20)]), forKey: "gemini.chain")
        let gemini = GeminiClient(api: "http://127.0.0.1:\(port)/v1beta/", store: store, patience: 2, gemmaPatience: 2, key: { "khoa-gia" })
        let lines = (0..<30).map { "line \($0)" }
        let start = Date()
        let out = try await gemini.translate(context: [], lines: lines, source: "en", heard: true)
        let took = Date().timeIntervalSince(start)
        guard out.compactMap({ $0 }).count == 30, out[29] == "câu 29" else { throw Wrong(text: "thiếu câu: \(out)") }
        let first = await google.calls
        guard first == ["gemini-4-hydrogen", "gemini-3-flash-preview", "gemini-helium", "gemini-3.8-flash", "gemini-3.1-flash-lite"] else { throw Wrong(text: "gọi sai: \(first)") }
        guard took < 8 else { throw Wrong(text: "chờ mô hình im lặng tới \(took) giây") }
        // Đoạn sau phải bỏ qua mấy mô hình vừa hỏng, không gọi lại.
        _ = try await gemini.translate(context: [], lines: lines, source: "en", heard: true)
        let second = Array(await google.calls.dropFirst(first.count))
        guard second == ["gemini-3.1-flash-lite"] else { throw Wrong(text: "đoạn sau gọi: \(second)") }
        guard await google.lists == 1 else { throw Wrong(text: "hỏi danh sách \(await google.lists) lần") }
        let used = (store.data(forKey: "gemini.usage")).flatMap { try? JSONDecoder().decode(GeminiClient.Usage.self, from: $0) }
        guard used?.calls["gemini-3-flash-preview", default: 0] == 0, used?.calls["gemini-3.1-flash-lite"] == 2 else { throw Wrong(text: "đếm lượt sai: \(used?.calls ?? [:])") }
        // Mọi mô hình đều không chịu dịch: phải báo đúng kiểu để vòng dịch bỏ qua câu đó.
        await google.block()
        do {
            _ = try await gemini.translate(context: [], lines: ["x"], source: "en", heard: true)
            throw Wrong(text: "không ai dịch mà vẫn trả lời")
        } catch let error as TranslateError { guard error.refused, !error.exhausted else { throw Wrong(text: "báo sai: " + error.text) } }
        return "đổi 4 lần trong \(String(format: "%.1f", took)) giây, đủ 30 câu, đoạn sau không gọi lại mô hình hỏng"
    }

    /// Đi trọn đường anh sẽ đi: chọn Nano, SenseVoice nhận ra tiếng Nhật, phụ đề tự sang Nano; mở lại phim vẫn là Nano.
    private func switchesToNano() async throws -> String {
        guard let url = URL(string: "http://127.0.0.1:8090/ja-dai.m4a") else { return "" }
        guard ((try await URLSession.shared.data(from: url).1) as? HTTPURLResponse)?.statusCode == 200 else { return "máy này không có giọng để thử" }
        PickedEar.kind = .nano
        defer { PickedEar.kind = .foreign }
        let length = Int64(try await AVURLAsset(url: url).load(.duration).seconds * 1000)
        let item = PlayItem(source: .local, fileId: "thu-\(UUID())", folderId: "", name: "thu.mp4")
        let subtitles = SubtitleModel(catalog: Catalog(pikpak: PikPakModel(), nas: NasModel()), translators: Translators())
        subtitles.soundSource = { HeardFilm.Sound(link: PlayLink(url: url)) }
        var switched = false
        subtitles.onSwitch = { switched = true }
        subtitles.open(for: item, folder: [])
        subtitles.hear(.foreign)
        defer { subtitles.close() }
        var late = 0
        while true {
            subtitles.follow(0, of: length)
            guard let heard = subtitles.heard else { throw Wrong(text: "mất phụ đề AI") }
            if let problem = heard.problem { throw Wrong(text: heard.kind.ear + ": " + problem) }
            // Vừa nghe xong bằng SenseVoice thì chờ thêm chút cho nó đổi.
            if heard.isFinished && !heard.isReading { late += 1 }
            if late > 0 && heard.kind == .nano && heard.isFinished || late > 50 {
                guard switched, heard.kind == .nano, heard.language == "ja", PickedEar.isHeavy else { throw Wrong(text: "nghe xong mà vẫn là \(heard.kind.ear), tiếng “\(heard.language)”") }
                break
            }
            try await Task.sleep(for: .milliseconds(200))
        }
        let text = subtitles.heard?.lines.map(\.text).joined(separator: " | ") ?? ""
        guard text.contains("天気"), text.contains("映画"), text.contains("週末") else { throw Wrong(text: "nghe ra: " + text) }
        subtitles.close()
        guard !PickedEar.isHeavy, let known = HeardFilm.known(item.id), known.kind == .nano, known.language == "ja" else { throw Wrong(text: "đóng phim rồi không nhớ là nghe bằng Nano") }
        PickedEar.kind = .foreign
        guard HeardFilm.known(item.id)?.kind == .foreign else { throw Wrong(text: "đổi về SenseVoice mà phim cũ vẫn mở Nano") }
        return text
    }

    /// Câu tiếng Anh ở đầu phim Nhật không được làm máy tưởng phim Anh. Câu đó nói tiếng Anh thật nên vẫn ghi tiếng Anh.
    private func mixedStart() async throws -> String {
        guard let url = URL(string: "http://127.0.0.1:8090/ja-dai.m4a") else { return "" }
        guard ((try await URLSession.shared.data(from: url).1) as? HTTPURLResponse)?.statusCode == 200 else { return "máy này không có giọng để thử" }
        let film = HeardFilm(.foreign, film: "thu-\(UUID())", track: nil) { HeardFilm.Sound(link: PlayLink(url: url)) }
        defer { film.close() }
        let length = Int64(try await AVURLAsset(url: url).load(.duration).seconds * 1000)
        func listen() async throws -> String {
            while !film.isFinished || film.isReading {
                film.follow(0, of: length)
                if let problem = film.problem { throw Wrong(text: problem) }
                try await Task.sleep(for: .milliseconds(200))
            }
            return film.lines.map(\.text).joined(separator: " | ")
        }
        let text = try await listen()
        guard film.language == "ja", text.contains("天気") else { throw Wrong(text: "tiếng “\(film.language)”: \(text)") }
        film.speak("ja")
        guard film.lines.isEmpty, film.isFixed else { throw Wrong(text: "chọn tiếng mà không nghe lại") }
        let again = try await listen()
        guard again.contains("天気"), film.language == "ja" else { throw Wrong(text: "nghe lại ra: \(again)") }
        return text
    }

    private func hearShort(_ file: String, _ kind: HeardFilm.Kind, _ words: [String]) async throws -> String {
        guard let url = URL(string: "http://127.0.0.1:8090/\(file).m4a") else { return "" }
        guard ((try await URLSession.shared.data(from: url).1) as? HTTPURLResponse)?.statusCode == 200 else { return "máy này không có giọng để thử" }
        let film = HeardFilm(kind, film: "thu-\(UUID())", track: nil, language: kind == .nano ? file : "") { HeardFilm.Sound(link: PlayLink(url: url)) }
        defer { film.close() }
        let length = Int64(try await AVURLAsset(url: url).load(.duration).seconds * 1000)
        while !film.isFinished || film.isReading {
            film.follow(0, of: length)
            if let problem = film.problem { throw Wrong(text: problem) }
            try await Task.sleep(for: .milliseconds(200))
        }
        let text = film.lines.map(\.text).joined(separator: " | ")
        if kind == .tiny, film.language != file { throw Wrong(text: "nhận nhầm tiếng: “\(film.language)”, nghe ra: \(text)") }
        guard words.allSatisfy({ text.lowercased().contains($0) }) else {
            throw Wrong(text: "nghe ra: " + film.lines.map { "\($0.start)-\($0.end) \($0.text)" }.joined(separator: " | ") + "; đã nghe \(film.done), dài \(length)")
        }
        guard kind == .haas else { return text }
        var info = task_vm_info_data_t(), size = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let ok = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &size) } }
        return text + (ok == KERN_SUCCESS ? "; app đang dùng \(info.phys_footprint >> 20) MB RAM" : "")
    }

    /// Không có tài khoản để thử: chỉ xem TDLib mở được, trả lời, và báo sai API ID.
    private func telegram() async throws -> String {
        var states: [String] = []
        let link = TelegramLink.shared
        link.onUpdates = { for reply in $0 where reply.type == "updateAuthorizationState" { states.append(reply.map.object("authorization_state")?.text("@type") ?? "") } }
        link.open()
        let version = try await link.ask(["@type": "getOption", "name": "version"], seconds: 20).map.text("value")
        let home = try folder("telegram")
        try await link.ask([
            "@type": "setTdlibParameters", "use_test_dc": false, "database_directory": home.path, "files_directory": home.path,
            "database_encryption_key": "", "use_file_database": true, "use_chat_info_database": true, "use_message_database": true,
            "use_secret_chats": false, "api_id": 1, "api_hash": "00000000000000000000000000000000", "system_language_code": "vi",
            "device_model": "iPhone", "system_version": "18", "application_version": "thử",
        ], seconds: 20)
        while !states.contains("authorizationStateWaitPhoneNumber") { try await Task.sleep(for: .milliseconds(100)) }
        guard let media = TelegramMedia([
            "id": 5_242_880, "chat_id": -100_123, "date": 1_700_000_000, "can_be_saved": true,
            "content": ["@type": "messageVideo", "caption": ["text": "Phim thử tập 1\nghi chú"], "video": [
                "duration": 1500, "file_name": "", "mime_type": "video/mp4",
                "video": ["id": 7, "size": 1000, "expected_size": 1000, "local": ["path": ""] as JSONMap] as JSONMap,
            ] as JSONMap] as JSONMap,
        ]), media.name == "Phim thử tập 1.mp4", media.kind == .video, media.id == "-100123:5242880" else { throw Wrong(text: "đọc tin sai") }
        link.tell(["@type": "close"])
        return "TDLib \(version), " + states.joined(separator: " → ")
    }

    private func shareLinks() throws -> String {
        let pasted = PastedLinks("xem đi https://mypikpak.com/s/VOabc123?pwd=k9x2 nhé")
        guard let share = pasted.shares.first, share == PikPakShare(id: "VOabc123", passCode: "k9x2") else { throw Wrong(text: "đọc sai link") }
        let store = ShareLinks.shared
        store.add(share)
        store.add(PikPakShare(id: "VOabc123")) // bấm lại link không kèm mật khẩu: vẫn nhớ mật khẩu cũ
        guard store.links.filter({ $0.id == "VOabc123" }).count == 1, store.share("VOabc123").passCode == "k9x2" else { throw Wrong(text: "quên mật khẩu link") }
        store.name("VOabc123", after: [PikPakFile(json: ["name": "Mùa 1"]), PikPakFile(json: ["name": "Mùa 2"])])
        guard store.links.first?.name == "Mùa 1 và 1 mục khác" else { throw Wrong(text: "đặt tên sai: \(store.links.first?.name ?? "")") }
        store.add(ShareLinks.Copy(id: "x", name: "Tập 1.mkv", size: 2_254_857_830))
        let all = SelfTestData.shared
        guard all[0].folder == .share(id: "VOabc123", parent: "a"), all[1].isVideo, all[1].playItem.server == "VOabc123", all[2].isSubtitle,
              all[1].playItem.id != PlayItem(source: .pikPak, fileId: "b", folderId: "", name: "").id else { throw Wrong(text: "đọc sai mục trong link") }
        // Phim xem dở của các bản trước không có mã link: phải đọc lại được và vẫn là phim trong kho.
        let old = try JSONDecoder().decode(PlayItem.self, from: Data(#"{"source":"pikPak","fileId":"b","folderId":"","name":"x"}"#.utf8))
        guard old.server == nil else { throw Wrong(text: "phim cũ bị hiểu thành link") }
        return "nhớ mật khẩu, đặt tên, tách khỏi phim trong kho"
    }

    private func telegramWords() throws -> String {
        let all = SelfTestData.chat.compactMap { TelegramMessage($0) }
        guard all.count == 69 else { throw Wrong(text: "đọc được \(all.count) tin") }
        let links = all.flatMap { m in m.body.text.runs.compactMap { run in run.link.map { (String(m.body.text[run.range].characters), $0) } } }
        func door(_ i: Int) -> TelegramText.Door { TelegramText.door(links[i].1) }
        guard links.count == 2, links[0].0 == "mypikpak.com/s/VOabc123", door(0) == .pikpak("https://mypikpak.com/s/VOabc123"), case .pikpak = door(1) else {
            throw Wrong(text: "link: \(links)")
        }
        let doors: [(String, TelegramText.Door)] = [
            ("example.com/a?b=1", .page(URL(string: "https://example.com/a?b=1")!)), ("https://t.me/abc/12", .telegram("https://t.me/abc/12")),
            ("ed2k://|file|a%20b.mkv|5|", .pikpak("ed2k://|file|a%20b.mkv|5|")),
            ("tel:0912345678", .system), ("mailto:a@b.vn", .system),
        ]
        for (text, want) in doors { guard let url = TelegramText.url(text), TelegramText.door(url) == want else { throw Wrong(text: "\(text) mở sai chỗ") } }
        guard all.first(where: { $0.body.isNotice })?.body.plain == "đã vào nhóm", all[64].replyTo == 63 << 20, all[62].line == "Video · Tập 2 có phụ đề",
              case .failed = all[65].delivery, all[63].body.media?.kind == .file else { throw Wrong(text: "đọc sai loại tin: \(all[62].line)") }
        return "69 tin, 2 link"
    }

    /// Chưa đăng nhập thì TDLib từ chối, nhưng phải là vì chưa đăng nhập chứ không phải vì không hiểu yêu cầu.
    private func telegramAsks() async throws -> String {
        TelegramLink.shared.open()
        defer { TelegramLink.shared.tell(["@type": "close"]) }
        let talk = TelegramTalk(chat: 5, topic: 7)
        let some = try folder("gui").appending(path: "a.txt")
        try "thử".write(to: some, atomically: true, encoding: .utf8)
        guard let message = TelegramMessage(SelfTestData.chat[0]) else { return "" }
        let asks: [(String, @MainActor () async throws -> Void)] = [
            ("gửi chữ", { try await talk.send("thử", replyTo: 9) }), ("gửi file", { try await talk.send(file: some, asPhoto: false, caption: "x", replyTo: 0) }),
            ("tìm", { _ = try await talk.search("a") }), ("chuyển tiếp", { try await TelegramTalk.forward(message, to: 6) }),
            ("xoá", { try await TelegramTalk.delete(message, forEveryone: true) }), ("gửi lại", { try await talk.resend(message) }), ("vào nhóm", { try await talk.join() }),
            ("link tin", { _ = try await TelegramTalk.address(chat: 5, message: 9) }), ("chủ đề", { _ = try await TelegramModel.shared.topics(of: 5) }),
            ("kho file", { _ = try await TelegramModel.shared.find("epub", chat: nil, topic: nil, filter: .file, after: "") }),
        ]
        for (name, ask) in asks {
            do { try await ask() } catch let error as TelegramError {
                guard !error.raw.contains("parse") else { throw Wrong(text: name + ": " + error.raw) }
                continue
            }
            throw Wrong(text: name + ": không bị từ chối")
        }
        await talk.newest()
        return "\(asks.count) yêu cầu; tải tin: \(talk.error ?? "không lỗi")"
    }

    /// Trang có khung khác máy chủ chứa phim, kèm một link mà máy chủ từ chối.
    /// Máy chủ giả như các trang phim thật: mỗi lần mở trang được một phiên, phiên tải được một số mẩu rồi hết hạn cả danh sách.
    private actor Sessions {
        private var left: [String: Int] = [:]
        private(set) var opened = 0

        func answer(_ path: String) -> LocalServer.Answer {
            let parts = path.split(separator: "/").map(String.init)
            if parts.first == "trang" {
                opened += 1
                left["s\(opened)"] = 28
                // Quảng cáo đứng trước phim: app phải tự nhận ra đâu là phim đang tải dở.
                let html = "<title>Thử</title><script>fetch('/qc/s\(opened)/list.m3u8');setTimeout(function(){fetch('/a/s\(opened)/list.m3u8')},1500)</script>"
                return LocalServer.Answer(type: "text/html", body: Data(html.utf8))
            }
            guard parts.count == 3, let more = left[parts[1]], more > 0 else { return LocalServer.Answer(status: 404) }
            if parts[2] == "list.m3u8" {
                let lines = (0..<Tickets.pieces).map { "#EXTINF:4,\n\($0)\n" }.joined()
                return LocalServer.Answer(type: "application/vnd.apple.mpegurl",
                                          body: Data(("#EXTM3U\n#EXT-X-TARGETDURATION:4\n" + lines + "#EXT-X-ENDLIST\n").utf8))
            }
            guard let i = Int(parts[2]) else { return LocalServer.Answer(status: 404) }
            left[parts[1]] = more - 1
            return LocalServer.Answer(type: "video/mp2t", body: Tickets.body(parts[0], i))
        }
    }

    private func renewsFromPage() async throws -> String {
        let sessions = Sessions()
        let server = LocalServer { await sessions.answer($0) }
        defer { withExtendedLifetime(server) {} }
        let port = try await server.start()
        _ = await sessions.answer("/trang")
        guard let page = URL(string: "http://127.0.0.1:\(port)/trang"), let url = URL(string: "http://127.0.0.1:\(port)/a/s1/list.m3u8") else { return "" }
        let manager = DownloadManager(catalog: Catalog(pikpak: PikPakModel(), nas: NasModel()))
        let job = DownloadJob(name: "thu-link-moi", kind: .hls, url: url, page: page)
        manager.add(job)
        defer { manager.remove(job.id) }
        while true {
            try await Task.sleep(for: .milliseconds(300))
            guard let now = manager.jobs.first(where: { $0.id == job.id }) else { throw Wrong(text: "mất việc tải") }
            if now.state == .failed { throw Wrong(text: (now.message ?? "hỏng") + " | mở trang \(await sessions.opened - 1) lần | " + LinkFinder.trace.joined(separator: ", ")) }
            guard now.state == .done, let saved = now.saved else { continue }
            let file = LocalFiles.url(saved)
            defer { try? FileManager.default.removeItem(at: file) }
            guard try Data(contentsOf: file) == Tickets.whole("a") else { throw Wrong(text: "phim ghép sai nội dung") }
            return "tự mở trang \(await sessions.opened - 1) lần, phim đủ \(Tickets.pieces) mẩu, đúng thứ tự"
        }
    }

    private func pageFilm() async throws -> String {
        let url = try await playlist(disguised: false)
        let film = try Data(contentsOf: try await HLSDownload.run(url, audio: nil, headers: [:], folder: try folder("trang"), meter: DownloadMeter()).file)
        let server = LocalServer { path in
            switch path {
            case "/trang": return LocalServer.Answer(type: "text/html", body: Data(#"<title>Thử</title><script>fetch('/mat.mp4').catch(function(){})</script><iframe width=300 height=200 src="/khung"></iframe>"#.utf8))
            case "/khung": return LocalServer.Answer(type: "text/html", body: Data(#"<video src="/phim.mp4" muted autoplay playsinline width=280></video>"#.utf8))
            case "/phim.mp4": return LocalServer.Answer(type: "video/mp4", body: film)
            default: return LocalServer.Answer(status: 404)
            }
        }
        let port = try await server.start()
        let model = BrowserModel()
        let tab = BrowserTab(browser: model)
        guard let page = URL(string: "http://127.0.0.1:\(port)/trang") else { return "" }
        tab.open(page)
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }.first
        if let web = tab.web { window?.addSubview(web) }
        defer { tab.sleep() }
        while tab.film == nil || tab.film?.isPaused == true { try await Task.sleep(for: .milliseconds(200)) }
        guard let first = tab.film, first.length > 35 else { throw Wrong(text: "độ dài \(tab.film?.length ?? 0)") }
        guard await tab.send("skip", 10), await tab.send("skip", 10), await tab.send("rate", 1.5) else { throw Wrong(text: "không ra lệnh được") }
        try await Task.sleep(for: .seconds(2))
        await tab.refreshFilm()
        guard let then = tab.film, then.time > 20, then.rate == 1.5 else { throw Wrong(text: "tua ra \(tab.film?.time ?? -1), tốc độ \(tab.film?.rate ?? -1)") }
        await tab.send("full")
        try await Task.sleep(for: .seconds(3))
        await tab.refreshFilm()
        let full = tab.film?.isFull == true
        while tab.videos.first(where: { $0.url.lastPathComponent == "mat.mp4" })?.refused == nil { try await Task.sleep(for: .milliseconds(200)) }
        let good = tab.videos.first { $0.url.lastPathComponent == "phim.mp4" }
        guard good != nil, good?.refused == nil else { throw Wrong(text: "link tốt bị báo nhầm") }
        return "tua tới \(Int(then.time)) giây, 1,5x, toàn màn hình: \(full), cửa sổ nhỏ: \(then.canFloat), link 404 nhận đúng"
    }

    /// Trang có thẻ `<track>`, một file phụ đề tự tải, ảnh xem trước dạng .vtt, và danh sách HLS có luồng phụ đề cắt ba mẩu, mỗi mẩu tính giờ riêng.
    private func webSubtitles() async throws -> String {
        @Sendable func vtt(_ lines: String, _ map: String = "") -> LocalServer.Answer { LocalServer.Answer(type: "text/vtt", body: Data("WEBVTT\n\(map)\n\(lines)\n".utf8)) }
        let server = LocalServer { path in
            switch path {
            case "/trang": return LocalServer.Answer(type: "text/html", body: Data(#"""
                <title>Phim thử</title><video src="/khong.mp4" muted autoplay playsinline><track kind="subtitles" src="/anh.vtt" srclang="en" label="English"></video>
                <script>fetch('/loi.vtt');fetch('/thumbs.vtt');fetch('/xem.vtt');fetch('/phim.m3u8')</script>
                """#.utf8))
            case "/anh.vtt": return vtt("00:01.000 --> 00:02.000\nHello there")
            case "/loi.vtt": return vtt("00:01.000 --> 00:02.000\nLời của trang")
            case "/thumbs.vtt", "/xem.vtt": return vtt("00:01.000 --> 00:02.000\na.jpg#xywh=0,0,1,1")
            case "/phim.m3u8": return LocalServer.Answer(type: "application/vnd.apple.mpegurl", body: Data("""
                #EXTM3U
                #EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="s",NAME="Tiếng Việt",LANGUAGE="vi",URI="vi.m3u8"
                #EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=640x360,SUBTITLES="s"
                hinh.m3u8
                """.utf8))
            case "/hinh.m3u8": return LocalServer.Answer(type: "application/vnd.apple.mpegurl", body: Data("#EXTM3U\n#EXT-X-TARGETDURATION:6\n#EXTINF:6,\na.ts\n#EXT-X-ENDLIST\n".utf8))
            case "/vi.m3u8": return LocalServer.Answer(type: "application/vnd.apple.mpegurl", body: Data("#EXTM3U\n#EXTINF:6,\nv1.vtt\n#EXTINF:6,\nv2.vtt\n#EXTINF:6,\nv3.vtt\n#EXT-X-ENDLIST\n".utf8))
            case "/v1.vtt": return vtt("00:01.000 --> 00:03.000\nMột\n\n00:05.000 --> 00:07.000\nHai", "X-TIMESTAMP-MAP=MPEGTS:900000,LOCAL:00:00:00.000")
            case "/v2.vtt": return vtt("00:05.000 --> 00:07.000\nHai\n\n00:08.000 --> 00:09.000\nBa", "X-TIMESTAMP-MAP=MPEGTS:900000,LOCAL:00:00:00.000")
            case "/v3.vtt": return vtt("00:01.000 --> 00:02.000\nBốn", "X-TIMESTAMP-MAP=MPEGTS:1980000,LOCAL:00:00:00.000")
            default: return LocalServer.Answer(status: 404)
            }
        }
        let port = try await server.start(), tab = BrowserTab(browser: BrowserModel())
        guard let page = URL(string: "http://127.0.0.1:\(port)/trang") else { return "" }
        tab.open(page)
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }.first
        if let web = tab.web { window?.addSubview(web) }
        defer { tab.sleep() }
        let until = Date().addingTimeInterval(30)
        while tab.subtitles.count < 3 && Date() < until { try await Task.sleep(for: .milliseconds(200)) }
        try await Task.sleep(for: .seconds(3))
        let titles = tab.subtitles.map(\.title)
        guard titles.count == 3, titles.first == "Tiếng Việt", titles.contains("Tiếng Anh · English") || titles.contains("Tiếng Anh") else { throw Wrong(text: "bắt được \(titles)") }
        guard !tab.videos.contains(where: { $0.url.lastPathComponent == "vi.m3u8" }) else { throw Wrong(text: "luồng phụ đề bị tưởng là phim") }

        let catalog = Catalog(pikpak: PikPakModel(), nas: NasModel()), model = SubtitleModel(catalog: catalog, translators: Translators())
        let film = PlayItem(source: .web, fileId: "http://127.0.0.1:\(port)/phim.m3u8", folderId: "", name: "Phim thử", headers: ["Referer": page.absoluteString], isHLS: true, subs: tab.subtitles)
        model.open(for: film, folder: [])
        model.showsOriginal = true
        func line(at time: Int64) async -> String {
            for _ in 0..<40 {
                model.show(at: time)
                if !model.original.isEmpty { return model.original }
                try? await Task.sleep(for: .milliseconds(100))
            }
            return "trống (\(model.note ?? ""))"
        }
        let two = await line(at: 6000), four = await line(at: 13_500)
        model.close()
        guard two == "Hai", four == "Bốn" else { throw Wrong(text: "ghép mẩu ra “\(two)”, “\(four)”") }

        let kept = await WebSubtitles.keep(tab.subtitles, headers: [:], film: "Phim thử web")
        let saved = SavedSubtitles.list(PlayItem(source: .local, fileId: "Phim thử web.mp4", folderId: "", name: "Phim thử web.mp4"))
        defer { saved.forEach { try? SavedSubtitles.remove($0) } }
        guard kept == 3, saved.count == 3, saved.first?.lastPathComponent == "Phim thử web.vi.srt" else { throw Wrong(text: "cất \(kept), nhận lại \(saved.map(\.lastPathComponent))") }
        return "thấy \(titles.joined(separator: ", ")); bỏ ảnh xem trước; ba mẩu ghép đúng giờ; cất cùng phim \(kept) file"
    }

    private func filterParts() async throws -> String {
        guard let base = URL(string: "https://vi.du/loc/filters.txt") else { return "" }
        let inner = ["https://vi.du/loc/a.txt": "||a.com^\n!#include b.txt", "https://vi.du/loc/b.txt": "||b.com^"]
        let text = "||x.com^\n!#include a.txt\n!#if env_firefox\n||bo.com^\n!#include a.txt\n!#else\n||giu.com^\n!#endif\n!#if env_mobile && !env_firefox\n||dt.com^\n!#endif\n!#include ../ngoai.txt\n||y.com^"
        let out = await FilterIncludes.expand(text, from: base) { inner[$0.absoluteString] }
        let lines = out.split(whereSeparator: \.isNewline).map(String.init)
        guard lines == ["||x.com^", "||a.com^", "||b.com^", "||giu.com^", "||dt.com^", "||y.com^"] else { throw Wrong(text: lines.joined(separator: " ")) }
        return "hai tầng file con, điều kiện theo máy, không ra khỏi thư mục danh sách"
    }

    private func setAside() throws -> String {
        let folder = LocalFiles.url("thu-xoa"), film = folder.appending(path: "phim.mp4")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("phim".utf8).write(to: film)
        try Data("tieng".utf8).write(to: LocalFiles.soundFile(for: film))
        let one = try LocalFiles.setAside("thu-xoa/phim.mp4")
        guard !FileManager.default.fileExists(atPath: film.path), !FileManager.default.fileExists(atPath: LocalFiles.soundFile(for: film).path) else { throw Wrong(text: "chưa dời đi") }
        try one.restore()
        guard try String(contentsOf: film, encoding: .utf8) == "phim", FileManager.default.fileExists(atPath: LocalFiles.soundFile(for: film).path) else { throw Wrong(text: "lấy lại không đủ") }
        let whole = try LocalFiles.setAside("thu-xoa")
        try whole.restore()
        guard FileManager.default.fileExists(atPath: film.path) else { throw Wrong(text: "lấy lại thư mục không đủ") }
        return "file, tiếng đi kèm và cả thư mục đều lấy lại được"
    }

    private func watch() async throws -> String {
        let url = try await playlist(disguised: true)
        let local = try await HLSProxy.shared.open(url, headers: [:])
        let player = VLCMediaPlayer(options: ["--network-caching=1000"])
        let screen = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        player.drawable = screen
        player.media = VLCMedia(url: local)
        player.play()
        defer {
            player.stop()
            Task { await HLSProxy.shared.close() }
        }
        while player.time.intValue < 3000 {
            if player.state == .error { throw Wrong(text: "VLC báo lỗi") }
            try await Task.sleep(for: .milliseconds(200))
        }
        player.time = VLCTime(int: 25_000)
        while player.time.intValue < 26_000 { try await Task.sleep(for: .milliseconds(200)) }
        return "phát được, tua tới \(player.time.intValue / 1000) giây được, hình \(Int(player.videoSize.width))x\(Int(player.videoSize.height))"
    }
}
#endif
