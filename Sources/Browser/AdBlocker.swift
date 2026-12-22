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
        Source(id: "pgl", name: "Peter Lowe", note: "Máy chủ quảng cáo", isDefault: true, addresses: [
            mirror + "uBlockOrigin/uAssets/master/thirdparties/pgl.yoyo.org/as/serverlist",
        ]),
        Source(id: "privacy", name: "EasyPrivacy", note: "Chặn theo dõi, nặng", isDefault: false, addresses: [
            "https://easylist.to/easylist/easyprivacy.txt", mirror + "easylist/easylist/gh-pages/easyprivacy.txt",
        ]),
    ]

    /// Quy tắc đã sẵn sàng để gắn vào trang.
    private(set) var rules: [WKContentRuleList] = []
    private(set) var busy: String?
    private(set) var error: String?
    private(set) var updated = UserDefaults.standard.object(forKey: "adblock.updated") as? Date
    private(set) var count = UserDefaults.standard.integer(forKey: "adblock.count")

    var isOn = UserDefaults.standard.object(forKey: "adblock.on") as? Bool ?? true {
        didSet { UserDefaults.standard.set(isOn, forKey: "adblock.on") }
    }
    /// Trang anh cho phép hiện quảng cáo, tính theo tên miền gốc.
    private(set) var allowedSites = Set(UserDefaults.standard.stringArray(forKey: "adblock.sites") ?? [])
    private(set) var picked = Set(
        UserDefaults.standard.stringArray(forKey: "adblock.picked")
            ?? AdBlocker.sources.filter(\.isDefault).map(\.id))

    @ObservationIgnored private var prepared = false

    func isActive(on site: String) -> Bool { isOn && !allowedSites.contains(site) }

    func setAllowed(_ allowed: Bool, site: String) {
        if allowed { allowedSites.insert(site) } else { allowedSites.remove(site) }
        UserDefaults.standard.set(Array(allowedSites), forKey: "adblock.sites")
    }

    func setPicked(_ on: Bool, _ id: String) {
        if on { picked.insert(id) } else { picked.remove(id) }
        UserDefaults.standard.set(Array(picked), forKey: "adblock.picked")
    }

    /// Lần đầu mở trình duyệt: lấy quy tắc đã giữ; chưa có hoặc đã quá một tuần thì tải mới.
    func prepare() async {
        guard !prepared else { return }
        prepared = true
        guard let store = WKContentRuleListStore.default() else { return }
        for id in UserDefaults.standard.stringArray(forKey: "adblock.ids") ?? [] {
            if let list = await Self.saved(id, store) { rules.append(list) }
        }
        let old = updated.map { Date().timeIntervalSince($0) > 7 * 86_400 } ?? true
        if isOn && (rules.isEmpty || old) { await update() }
    }

    func update() async {
        guard busy == nil, let store = WKContentRuleListStore.default() else { return }
        error = nil
        defer { busy = nil }
        var texts: [String] = []
        for source in Self.sources where picked.contains(source.id) {
            busy = "Đang tải \(source.name)…"
            if let text = await Self.download(source.addresses) {
                texts.append(text)
            } else {
                error = "Chưa tải được \(source.name)."
            }
        }
        // Thiếu mạng thì giữ quy tắc cũ, đừng thay bằng bản thiếu.
        guard !texts.isEmpty, error == nil || rules.isEmpty else { return }

        busy = "Đang chuẩn bị bộ lọc…"
        let made = await FilterConverter.convert(texts)
        let stamp = Int(Date().timeIntervalSince1970)
        var lists: [WKContentRuleList] = []
        let all = made.block + made.hide
        let size = 25_000
        for start in stride(from: 0, to: all.count, by: size) {
            busy = "Đang nạp bộ lọc \(start / size + 1)/\((all.count + size - 1) / size)…"
            let part = Array(all[start..<min(start + size, all.count)])
            lists += await Self.compile(part, allow: made.allow, name: "ads-\(stamp)-\(start)", store: store)
        }
        guard !lists.isEmpty else {
            error = "WebKit không nhận bộ lọc."
            return
        }
        let ids = lists.compactMap(\.identifier)
        for old in UserDefaults.standard.stringArray(forKey: "adblock.ids") ?? [] where !ids.contains(old) {
            store.removeContentRuleList(forIdentifier: old) { _ in }
        }
        rules = lists
        count = all.count
        updated = Date()
        UserDefaults.standard.set(ids, forKey: "adblock.ids")
        UserDefaults.standard.set(count, forKey: "adblock.count")
        UserDefaults.standard.set(updated, forKey: "adblock.updated")
    }

    private static func saved(_ id: String, _ store: WKContentRuleListStore) async -> WKContentRuleList? {
        await withCheckedContinuation { done in
            store.lookUpContentRuleList(forIdentifier: id) { list, _ in done.resume(returning: list) }
        }
    }

    /// Một quy tắc hỏng làm WebKit từ chối cả danh sách: chia đôi để bỏ đúng phần hỏng.
    private static func compile(_ part: [String], allow: [String], name: String,
                                store: WKContentRuleListStore) async -> [WKContentRuleList] {
        let json = "[" + (part + allow).joined(separator: ",") + "]"
        let made: WKContentRuleList? = await withCheckedContinuation { done in
            store.compileContentRuleList(forIdentifier: name, encodedContentRuleList: json) { list, _ in
                done.resume(returning: list)
            }
        }
        if let made { return [made] }
        guard part.count > 800 else { return [] }
        let half = part.count / 2
        let left = await compile(Array(part[..<half]), allow: allow, name: name + "a", store: store)
        let right = await compile(Array(part[half...]), allow: allow, name: name + "b", store: store)
        return left + right
    }

    private static func download(_ addresses: [String]) async -> String? {
        for address in addresses {
            guard let url = URL(string: address) else { continue }
            let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 40)
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200, data.count > 1000 else { continue }
            return String(decoding: data, as: UTF8.self)
        }
        return nil
    }
}
