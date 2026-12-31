import CryptoKit
import Foundation
import Observation
import WebKit

/// Chặn quảng cáo trong trình duyệt: tải bộ lọc, đổi sang quy tắc của WebKit, giữ sẵn trên máy, mỗi tuần làm mới.
@MainActor
@Observable
final class AdBlocker {
    struct Source: Identifiable {
        let id: String
        let name: String
        let note: String
        let isDefault: Bool
        let addresses: [String]
    }

    private static let mirror = "https://raw.githubusercontent.com/"

    static let sources = [
        Source(id: "easylist", name: "EasyList", note: "Danh sách chính", isDefault: true, addresses: [
            "https://easylist.to/easylist/easylist.txt", mirror + "easylist/easylist/gh-pages/easylist.txt",
        ]),
        Source(id: "abpvn", name: "ABPVN", note: "Trang Việt Nam", isDefault: true, addresses: [
            "https://abpvn.com/filter/abpvn-ublock.txt", mirror + "abpvn/abpvn/master/filter/abpvn_ublock.txt",
        ]),
        Source(id: "ubo", name: "uBlock filters", note: "Bổ sung của uBlock", isDefault: true, addresses: [
            "https://ublockorigin.github.io/uAssets/filters/filters.txt",
            mirror + "uBlockOrigin/uAssets/master/filters/filters.txt",
        ]),
        Source(id: "ubo-unbreak", name: "uBlock: sửa trang lỗi", note: "Gỡ những chỗ chặn nhầm", isDefault: true, addresses: [
            "https://ublockorigin.github.io/uAssets/filters/unbreak.txt",
            mirror + "uBlockOrigin/uAssets/master/filters/unbreak.txt",
        ]),
        Source(id: "ubo-quick", name: "uBlock: sửa nhanh", note: "Quảng cáo mới, trang chống chặn quảng cáo", isDefault: true, addresses: [
            "https://ublockorigin.github.io/uAssets/filters/quick-fixes.txt",
            mirror + "uBlockOrigin/uAssets/master/filters/quick-fixes.txt",
        ]),
        Source(id: "ubo-badware", name: "uBlock: trang độc hại", note: "Lừa đảo, tải về giả", isDefault: true, addresses: [
            "https://ublockorigin.github.io/uAssets/filters/badware.txt",
            mirror + "uBlockOrigin/uAssets/master/filters/badware.txt",
        ]),
        Source(id: "pgl", name: "Peter Lowe", note: "Máy chủ quảng cáo", isDefault: true, addresses: [
            mirror + "uBlockOrigin/uAssets/master/thirdparties/pgl.yoyo.org/as/serverlist",
        ]),
        Source(id: "adguard-dns", name: "DNS AdGuard", note: "Tên miền quảng cáo của DNS AdGuard, nặng", isDefault: false, addresses: [
            "https://adguardteam.github.io/AdGuardSDNSFilter/Filters/filter.txt",
            mirror + "AdguardTeam/FiltersRegistry/master/filters/filter_15_DnsFilter/filter.txt",
        ]),
        Source(id: "privacy", name: "EasyPrivacy", note: "Chặn theo dõi, nặng", isDefault: false, addresses: [
            "https://easylist.to/easylist/easyprivacy.txt", mirror + "easylist/easylist/gh-pages/easyprivacy.txt",
        ]),
    ]

    /// Quy tắc đã sẵn sàng để gắn vào trang; quy tắc riêng của anh đứng cuối.
    var rules: [WKContentRuleList] { lists + (own.map { [$0] } ?? []) }
    private var lists: [WKContentRuleList] = []
    private var own: WKContentRuleList?
    /// Quy tắc anh tự viết hoặc chọn trên trang, mỗi dòng một quy tắc kiểu uBlock.
    private(set) var ownText = UserDefaults.standard.string(forKey: "adblock.own") ?? ""
    private(set) var ownError: String?
    /// Danh sách lọc thêm bằng link.
    private(set) var links = UserDefaults.standard.stringArray(forKey: "adblock.links") ?? []
    private(set) var busy: String?
    private(set) var error: String?
    private(set) var updated = UserDefaults.standard.object(forKey: "adblock.updated") as? Date
    private(set) var count = UserDefaults.standard.integer(forKey: "adblock.count")
    /// Số quy tắc WebKit không nhận ở lần cập nhật gần nhất.
    private(set) var refused = UserDefaults.standard.integer(forKey: "adblock.refused")

    /// Luật chạy bằng script trong trang: của bộ lọc, và của anh.
    private(set) var page = PageRules()
    private var ownPage = PageRules()
    /// Đổi mỗi khi các script chặn quảng cáo cần gắn lại.
    private(set) var stamp = 0

    var isOn = UserDefaults.standard.object(forKey: "adblock.on") as? Bool ?? true {
        didSet { UserDefaults.standard.set(isOn, forKey: "adblock.on") }
    }
    /// Trang anh cho phép hiện quảng cáo, tính theo tên miền gốc.
    private(set) var allowedSites = Set(UserDefaults.standard.stringArray(forKey: "adblock.sites") ?? [])
    private(set) var picked = AdBlocker.startingPicks()

    /// Danh sách bật sẵn mới thêm ở bản này thì bật cho cả máy đã từng chọn danh sách.
    private static func startingPicks() -> Set<String> {
        let ready = sources.filter(\.isDefault).map(\.id)
        guard let saved = UserDefaults.standard.stringArray(forKey: "adblock.picked") else { return Set(ready) }
        let known = UserDefaults.standard.stringArray(forKey: "adblock.known") ?? ["easylist", "abpvn", "ubo", "pgl", "privacy"]
        return Set(saved + ready.filter { !known.contains($0) })
    }

    // MARK: - Tự nhận biết banner

    /// Ẩn banner không danh sách nào ghi, nhận theo hình dáng và nơi nó dẫn tới.
    var findsBanners = UserDefaults.standard.object(forKey: "adblock.banners") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(findsBanners, forKey: "adblock.banners")
            stamp += 1
        }
    }
    /// Trang bị ẩn nhầm, anh đã tắt tự nhận biết banner ở đó.
    private(set) var bannerSites = Set(UserDefaults.standard.stringArray(forKey: "adblock.banners.off") ?? [])

    func findsBanners(on site: String) -> Bool { findsBanners && !bannerSites.contains(site) }

    func setFindsBanners(_ on: Bool, site: String) {
        if on { bannerSites.remove(site) } else { bannerSites.insert(site) }
        UserDefaults.standard.set(Array(bannerSites), forKey: "adblock.banners.off")
        stamp += 1
    }

    /// Luật chạy bằng script cho một máy chủ.
    func pageRules(_ host: String, isFrame: Bool) -> PageRules.Found {
        var out = page.found(host, isFrame: isFrame)
        let mine = ownPage.found(host, isFrame: isFrame)
        out.css += mine.css
        out.steps += mine.steps
        out.calls += mine.calls
        out.isQuiet = out.isQuiet || mine.isQuiet
        return out
    }

    private static var pageFile: URL {
        URL.applicationSupportDirectory.appending(path: "adblock-page.txt")
    }

    @ObservationIgnored private var restoring: Task<Void, Never>?
    @ObservationIgnored private var prepared = false

    func isActive(on site: String) -> Bool { isOn && !allowedSites.contains(site) }

    func setAllowed(_ allowed: Bool, site: String) {
        if allowed { allowedSites.insert(site) } else { allowedSites.remove(site) }
        UserDefaults.standard.set(Array(allowedSites), forKey: "adblock.sites")
    }

    func setPicked(_ on: Bool, _ id: String) {
        if on { picked.insert(id) } else { picked.remove(id) }
        UserDefaults.standard.set(Array(picked), forKey: "adblock.picked")
        UserDefaults.standard.set(Self.sources.map(\.id), forKey: "adblock.known")
    }

    /// Lấy quy tắc đã giữ trên máy, không cần mạng.
    func restore() async {
        let work = restoring ?? Task { await readSaved() }
        restoring = work
        await work.value
    }

    private func readSaved() async {
        guard let store = WKContentRuleListStore.default() else { return }
        for id in UserDefaults.standard.stringArray(forKey: "adblock.ids") ?? [] {
            if let list = await Self.saved(id, store) { lists.append(list) }
        }
        if let text = try? String(contentsOf: Self.pageFile, encoding: .utf8) { page = await PageRules.read([text]) }
        if !ownText.isEmpty {
            own = isOldFormat ? nil : await Self.saved("own", store)
            if own == nil { await setOwn(ownText) } else { ownPage = await PageRules.read([ownText]) }
        }
        stamp += 1
    }

    /// Lần đầu mở trình duyệt: lấy quy tắc đã giữ; chưa có hoặc đã quá một tuần thì tải mới.
    func prepare() async {
        await restore()
        guard !prepared else { return }
        prepared = true
        let old = updated.map { Date().timeIntervalSince($0) > 7 * 86_400 } ?? true
        // Máy lên từ bản cũ chưa có luật chạy trong trang: tải lại một lần.
        if isOn && (lists.isEmpty || old || page.isEmpty || isOldFormat) { await update() }
    }

    /// Bộ quy tắc giữ trên máy dựng từ bản app cũ: 2 là chừa khung kiểm tra của Cloudflare, 3 là có cả các file con của uBlock,
    /// 4 là hiểu đủ các ngoại lệ của luật ẩn.
    private var isOldFormat: Bool { UserDefaults.standard.integer(forKey: "adblock.format") < Self.format }
    private static let format = 4

    /// Một câu cho trang Cài đặt.
    var summary: String {
        guard isOn else { return "Đang tắt" }
        guard count > 0, let updated else { return "Đang bật · bộ lọc tự tải khi mở trình duyệt" }
        return "Đang bật · \(count.formatted()) quy tắc · cập nhật \(updated.formatted(.dateTime.day().month()))"
    }

    var ownCount: Int { ownText.split(whereSeparator: \.isNewline).filter { !$0.hasPrefix("!") }.count }

    /// Thay toàn bộ quy tắc riêng, có tác dụng ngay ở trang tải sau đó.
    func setOwn(_ text: String) async {
        let clean = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        ownText = clean.joined(separator: "\n")
        ownError = nil
        UserDefaults.standard.set(ownText, forKey: "adblock.own")
        ownPage = await PageRules.read([ownText])
        stamp += 1
        guard let store = WKContentRuleListStore.default() else { return }
        let made = await FilterConverter.convert([ownText])
        defer { keepUp() }
        let all = made.block + made.hide + made.generic
        guard !all.isEmpty || !made.allow.isEmpty else {
            own = nil
            store.removeContentRuleList(forIdentifier: "own") { _ in }
            if ownCount > 0 && ownPage.steps + ownPage.calls == 0 && ownExceptions.isEmpty { ownError = "Các quy tắc này iPhone không dùng được." }
            return
        }
        // Quy tắc nào viết sai thì bỏ đúng quy tắc đó, các quy tắc còn lại vẫn chạy.
        var good = (all, made.allow)
        var new = await Self.make(good.0 + good.1, "own", store)
        if new == nil {
            good = (await Self.fits(all, store), await Self.fits(made.allow, store))
            store.removeContentRuleList(forIdentifier: "own-thu") { _ in }
            new = await Self.make(good.0 + good.1, "own", store)
            let lost = all.count + made.allow.count - good.0.count - good.1.count
            ownError = lost > 0 && new != nil ? "\(lost) quy tắc viết sai, iPhone bỏ qua." : "Có quy tắc viết sai nên iPhone không nhận."
        }
        own = new
    }

    /// Những quy tắc WebKit nhận được.
    private static func fits(_ rules: [String], _ store: WKContentRuleListStore) async -> [String] {
        if rules.isEmpty { return [] }
        if await make(rules, "own-thu", store) != nil { return rules }
        guard rules.count > 1 else { return [] }
        let half = rules.count / 2
        let left = await fits(Array(rules[..<half]), store)
        return left + (await fits(Array(rules[half...]), store))
    }

    /// Ngoại lệ tự viết. WebKit chỉ cho ngoại lệ gỡ luật nằm cùng danh sách, nên phải ghép vào các danh sách tải về.
    private var ownExceptions: String { Self.exceptions(in: ownText) }

    static func exceptions(in text: String) -> String {
        text.split(whereSeparator: \.isNewline).filter { $0.hasPrefix("@@") || $0.contains("#@#") }.joined(separator: "\n")
    }

    /// Ngoại lệ tự viết đã đổi: dựng lại các danh sách tải về, từ chữ đã cất nên không phải tải lại.
    private func keepUp() {
        guard isOn, !isOldFormat, !lists.isEmpty, busy == nil, ownExceptions != UserDefaults.standard.string(forKey: "adblock.exceptions") ?? "" else { return }
        busy = "Đang chuẩn bị bộ lọc…"
        Task {
            let ids = Self.sources.map(\.id).filter(picked.contains) + links, texts = ids.compactMap(Self.keptText)
            if texts.count == ids.count, let store = WKContentRuleListStore.default() {
                error = nil
                let before = ownExceptions
                await build(texts, store)
                busy = nil
                if ownExceptions != before { keepUp() } // anh sửa tiếp trong lúc dựng
            } else {
                busy = nil
                await update()
            }
        }
    }

    func addOwn(_ rule: String) async {
        guard !ownText.split(whereSeparator: \.isNewline).contains(Substring(rule)) else { return }
        await setOwn(ownText.isEmpty ? rule : ownText + "\n" + rule)
    }

    /// Bỏ các phần tử đã ẩn trên một trang.
    func removeOwn(on site: String) async {
        await setOwn(ownText.split(whereSeparator: \.isNewline).filter { !$0.hasPrefix(site + "##") }.joined(separator: "\n"))
    }

    func ownCount(on site: String) -> Int { ownText.split(whereSeparator: \.isNewline).filter { $0.hasPrefix(site + "##") }.count }

    /// `false` khi link không hợp lệ hoặc đã có.
    func addLink(_ text: String) -> Bool {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.hasPrefix("http"), URL(string: clean)?.host != nil, !links.contains(clean) else { return false }
        links.append(clean)
        UserDefaults.standard.set(links, forKey: "adblock.links")
        return true
    }

    func removeLink(_ link: String) {
        links.removeAll { $0 == link }
        UserDefaults.standard.set(links, forKey: "adblock.links")
    }

    func update() async {
        guard busy == nil, let store = WKContentRuleListStore.default() else { return }
        error = nil
        defer { busy = nil }
        var texts: [String] = []
        /// Số danh sách vừa tải được, và các danh sách tải hỏng mà cũng chưa cất bản nào.
        var fresh = 0, lost: [String] = []
        func take(_ text: String?, _ id: String, _ name: String) {
            if let text {
                texts.append(text)
                fresh += 1
                Self.keepText(text, id)
            } else if let old = Self.keptText(id) {
                texts.append(old)
                error = "Chưa tải được \(name), đang dùng bản cũ."
            } else {
                lost.append(id)
                error = "Chưa tải được \(name)."
            }
        }
        for source in Self.sources where picked.contains(source.id) {
            busy = "Đang tải \(source.name)…"
            take(await Self.download(source.addresses), source.id, source.name)
        }
        for link in links {
            let name = URL(string: link)?.host ?? link
            busy = "Đang tải \(name)…"
            take(await Self.download([link], atLeast: 10), link, name)
        }
        // Mất mạng hẳn thì giữ quy tắc cũ. Thiếu một danh sách chưa có bản cất thì cũng giữ, nhưng chỉ một lần: link chết hẳn
        // không được chặn các danh sách khác cập nhật mãi.
        guard fresh > 0 else { return }
        let missedBefore = Set(UserDefaults.standard.stringArray(forKey: "adblock.missed") ?? [])
        UserDefaults.standard.set(lost, forKey: "adblock.missed")
        guard lists.isEmpty || missedBefore.isSuperset(of: lost) else { return }
        Self.forgetTexts(except: Self.sources.map(\.id).filter(picked.contains) + links)
        guard await build(texts, store) else { return }
        updated = Date()
        UserDefaults.standard.set(updated, forKey: "adblock.updated")
    }

    @discardableResult
    private func build(_ downloaded: [String], _ store: WKContentRuleListStore) async -> Bool {
        let exceptions = ownExceptions
        let texts = exceptions.isEmpty ? downloaded : downloaded + [exceptions]
        busy = "Đang chuẩn bị bộ lọc…"
        let made = await FilterConverter.convert(texts)
        let time = Int(Date().timeIntervalSince1970)
        var ready: [WKContentRuleList] = []
        var bad = 0
        // Luật ẩn nằm riêng từng danh sách, vì ngoại lệ gỡ mọi luật đứng trước nó trong cùng danh sách.
        let size = 25_000
        var parts: [(rules: [String], allow: [String])] = []
        for (rules, allow) in [(made.block, made.allow), (made.hide, made.allowHide + made.allow), (made.generic, made.allowGeneric + made.allow)] {
            for start in stride(from: 0, to: rules.count, by: size) { parts.append((Array(rules[start..<min(start + size, rules.count)]), allow)) }
        }
        let total = parts.reduce(0) { $0 + $1.rules.count }
        for (i, part) in parts.enumerated() {
            busy = "Đang nạp bộ lọc \(i + 1)/\(parts.count)…"
            let done = await Self.compile(part.rules, allow: part.allow, name: "ads-\(time)-\(i)", store: store)
            ready += done.lists
            bad += done.lost
        }
        guard !ready.isEmpty else {
            error = "WebKit không nhận bộ lọc."
            return false
        }
        let ids = ready.compactMap(\.identifier)
        for old in UserDefaults.standard.stringArray(forKey: "adblock.ids") ?? [] where !ids.contains(old) {
            store.removeContentRuleList(forIdentifier: old) { _ in }
        }
        lists = ready
        page = await PageRules.read(texts)
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? page.text.write(to: Self.pageFile, atomically: true, encoding: .utf8)
        stamp += 1
        count = total + page.steps + page.calls
        refused = bad
        UserDefaults.standard.set(refused, forKey: "adblock.refused")
        UserDefaults.standard.set(exceptions, forKey: "adblock.exceptions")
        UserDefaults.standard.set(ids, forKey: "adblock.ids")
        UserDefaults.standard.set(Self.format, forKey: "adblock.format")
        UserDefaults.standard.set(count, forKey: "adblock.count")
        return true
    }

    private static func saved(_ id: String, _ store: WKContentRuleListStore) async -> WKContentRuleList? {
        await withCheckedContinuation { done in
            store.lookUpContentRuleList(forIdentifier: id) { list, _ in done.resume(returning: list) }
        }
    }

    private static func make(_ rules: [String], _ name: String, _ store: WKContentRuleListStore) async -> WKContentRuleList? {
        let json = "[" + (rules + CheckFrame.allow).joined(separator: ",") + "]"
        return await withCheckedContinuation { done in
            store.compileContentRuleList(forIdentifier: name, encodedContentRuleList: json) { list, _ in done.resume(returning: list) }
        }
    }

    /// Một quy tắc hỏng làm WebKit từ chối cả danh sách: chia đôi để bỏ đúng phần hỏng.
    private static func compile(_ part: [String], allow: [String], name: String,
                                store: WKContentRuleListStore) async -> (lists: [WKContentRuleList], lost: Int) {
        if let made = await make(part + allow, name, store) { return ([made], 0) }
        guard part.count > 50 else { return ([], part.count) }
        let half = part.count / 2
        let left = await compile(Array(part[..<half]), allow: allow, name: name + "a", store: store)
        let right = await compile(Array(part[half...]), allow: allow, name: name + "b", store: store)
        return (left.lists + right.lists, left.lost + right.lost)
    }

    /// Chữ của từng danh sách ở lần tải được gần nhất, để danh sách nào hỏng thì dùng tạm bản cũ của nó.
    private nonisolated static let textFolder = URL.applicationSupportDirectory.appending(path: "adblock-lists")

    private nonisolated static func textName(_ id: String) -> String {
        SHA256.hash(data: Data(id.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined() + ".txt"
    }

    nonisolated static func keepText(_ text: String, _ id: String) {
        try? FileManager.default.createDirectory(at: textFolder, withIntermediateDirectories: true)
        try? text.write(to: textFolder.appending(path: textName(id)), atomically: true, encoding: .utf8)
    }

    nonisolated static func keptText(_ id: String) -> String? { try? String(contentsOf: textFolder.appending(path: textName(id)), encoding: .utf8) }

    nonisolated static func forgetTexts(except ids: [String]) {
        let kept = Set(ids.map(textName))
        for name in (try? FileManager.default.contentsOfDirectory(atPath: textFolder.path(percentEncoded: false))) ?? [] where !kept.contains(name) {
            try? FileManager.default.removeItem(at: textFolder.appending(path: name))
        }
    }

    private static func download(_ addresses: [String], atLeast size: Int = 1000) async -> String? {
        for address in addresses {
            guard let url = URL(string: address) else { continue }
            let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 40)
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200, data.count > size else { continue }
            return await FilterIncludes.expand(String(decoding: data, as: UTF8.self), from: url) { await part($0) }
        }
        return nil
    }

    /// Một file con của danh sách; mạng chập chờn thì thử thêm lần nữa.
    private nonisolated static func part(_ url: URL) async -> String? {
        for _ in 0..<2 {
            let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 40)
            if let (data, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200 {
                return String(decoding: data, as: UTF8.self)
            }
        }
        return nil
    }
}
