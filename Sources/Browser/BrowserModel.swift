import Foundation
import Observation
import UIKit
import WebKit

/// Trình duyệt: các thẻ, trang ghim, lịch sử, chặn quảng cáo và lời nhắc trên trang.
@MainActor
@Observable
final class BrowserModel {
    struct Notice: Identifiable {
        let id = UUID()
        let text: String
        var action: (@MainActor () -> Void)?
    }

    struct PikPakLink: Identifiable {
        let text: String
        var id: String { text }
    }

    private(set) var tabs: [BrowserTab] = []
    private(set) var activeId = UUID()
    let store = BrowserStore()
    let blocker = AdBlocker()
    var notice: Notice?
    /// Link chia sẻ hoặc magnet vừa bấm, chờ gửi sang PikPak.
    var pikpakLink: PikPakLink?
    /// Trang đưa file để tải và anh đã bấm đồng ý.
    @ObservationIgnored var onDownload: ((DownloadJob) -> Void)?

    var guardsJumps = UserDefaults.standard.object(forKey: "browser.guard") as? Bool ?? true {
        didSet { UserDefaults.standard.set(guardsJumps, forKey: "browser.guard") }
    }

    /// Số trang giữ trong bộ nhớ cùng lúc; thẻ cũ hơn thì ngủ, chọn lại sẽ tải lại.
    private static let liveLimit = 5

    /// Trang được phép mở cửa sổ con.
    private(set) var popupSites = Set(UserDefaults.standard.stringArray(forKey: "browser.popups") ?? [])

    func opensPopups(_ site: String) -> Bool { popupSites.contains(site) }

    func setOpensPopups(_ on: Bool, site: String) {
        if on { popupSites.insert(site) } else { popupSites.remove(site) }
        UserDefaults.standard.set(Array(popupSites), forKey: "browser.popups")
    }

    /// Thẻ vừa đóng, mới nhất đứng cuối; mở lại được.
    private(set) var closed: [WebPage] = []

    init() {
        let saved = UserDefaults.standard.data(forKey: "browser.tabs")
            .flatMap { try? JSONDecoder().decode([WebPage].self, from: $0) } ?? []
        tabs = saved.map { BrowserTab(browser: self, url: $0.url, title: $0.title) }
        if tabs.isEmpty { tabs = [BrowserTab(browser: self)] }
        let index = UserDefaults.standard.integer(forKey: "browser.active")
        activeId = tabs[tabs.indices.contains(index) ? index : 0].id
    }

    var active: BrowserTab { tabs.first { $0.id == activeId } ?? tabs[0] }

    // MARK: - Thẻ

    /// Mở từ một trang trong thẻ riêng tư thì thẻ mới cũng riêng tư.
    func newTab(_ address: String? = nil, inBackground: Bool = false, isPrivate: Bool? = nil) {
        let tab = BrowserTab(browser: self, isPrivate: isPrivate ?? (address != nil && active.isPrivate))
        let place = tabs.firstIndex { $0.id == activeId }.map { $0 + 1 } ?? tabs.count
        tabs.insert(tab, at: address == nil ? tabs.count : place)
        if let url = address.flatMap({ URL(string: $0) }) { tab.open(url) }
        if inBackground { notice = Notice(text: "Đã mở thẻ mới ở nền") } else { select(tab) }
        trim()
        remember()
    }

    /// Cửa sổ con của một trang, WebKit tự mở địa chỉ trong đó.
    func popup(from parent: BrowserTab, address: String, _ config: WKWebViewConfiguration) -> WKWebView? {
        let tab = BrowserTab(browser: self, url: address, isPrivate: parent.isPrivate)
        guard let web = tab.adopt(config, from: parent) else { return nil }
        tabs.insert(tab, at: (tabs.firstIndex { $0.id == parent.id } ?? tabs.count - 1) + 1)
        select(tab)
        return web
    }

    func reopen(_ picked: WebPage? = nil) {
        guard let page = picked ?? closed.last else { return }
        closed.removeAll { $0 == page }
        newTab(page.url, isPrivate: false)
    }

    /// Bật, tắt chặn quảng cáo cho trang đang mở.
    func toggleBlocking() {
        let site = active.site
        guard !site.isEmpty else { return }
        if blocker.isOn { blocker.setAllowed(blocker.isActive(on: site), site: site) } else {
            blocker.isOn = true
            blocker.setAllowed(false, site: site)
        }
        notice = Notice(text: blocker.isActive(on: site) ? "Đang chặn quảng cáo trên \(site)." : "Đã tắt chặn quảng cáo trên \(site).")
        refreshRules()
        active.reload()
    }

    func select(_ tab: BrowserTab) {
        if tab.id != activeId { active.web?.pauseAllMediaPlayback() }
        activeId = tab.id
        tab.showBar()
        if !tab.showsStart { tab.wake() }
        tab.lastUsed = Date()
        trim()
        remember()
    }

    func close(_ tab: BrowserTab, keeps: Bool = true) {
        guard let i = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        let parent = tab.opener
        if keeps { remember(closed: tab) }
        tab.sleep()
        tabs.remove(at: i)
        if tabs.isEmpty { tabs = [BrowserTab(browser: self)] }
        dropPrivate()
        if tab.id == activeId { select(tabs.first { $0 === parent } ?? tabs[min(i, tabs.count - 1)]) }
        remember()
    }

    private func remember(closed tab: BrowserTab) {
        guard !tab.isPrivate, !tab.showsStart, tab.url.hasPrefix("http") else { return }
        closed.append(WebPage(url: tab.url, title: tab.title))
        if closed.count > 20 { closed.removeFirst() }
    }

    /// Xoá mọi chỗ còn ghi tên trang đã mở. Thẻ đang mở và dấu trang giữ nguyên.
    func clearHistory() {
        store.clearHistory()
        closed = []
        popupSites = []
        UserDefaults.standard.removeObject(forKey: "browser.popups")
        BrowserTab.forgetZooms()
    }

    private func dropPrivate() {
        if !tabs.contains(where: \.isPrivate) { PrivateStore.close() }
    }

    func closeAll() {
        tabs.forEach { remember(closed: $0); $0.sleep() }
        PrivateStore.close()
        tabs = [BrowserTab(browser: self)]
        activeId = tabs[0].id
        remember()
    }

    private func trim() {
        let live = tabs.filter { $0.web != nil && $0.id != activeId }.sorted { $0.lastUsed > $1.lastUsed }
        live.dropFirst(Self.liveLimit - 1).forEach { $0.sleep() }
    }

    func remember() {
        let open = tabs.filter { !$0.isPrivate }
        let pages = open.map { WebPage(url: $0.showsStart ? "" : $0.url, title: $0.title) }
        UserDefaults.standard.set(try? JSONEncoder().encode(pages), forKey: "browser.tabs")
        UserDefaults.standard.set(open.firstIndex { $0.id == activeId } ?? 0, forKey: "browser.active")
    }

    // MARK: - Mở trang

    func go(_ typed: String) {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if Self.isPikPakLink(text) {
            sendToPikPak(text)
        } else if let url = WebAddress.url(from: text) {
            active.open(url)
            remember()
        }
    }

    /// Mở lại trang để bắt link mới: đang có thẻ thì tải lại thẻ đó.
    func show(_ page: URL) {
        guard let tab = tabs.first(where: { !$0.showsStart && $0.url == page.absoluteString }) else { return newTab(page.absoluteString) }
        let slept = tab.web == nil
        select(tab)
        if !slept { tab.reload() }
    }

    func visited(_ tab: BrowserTab) {
        if !tab.isPrivate { store.visit(tab.url, title: tab.title) }
        remember()
    }

    /// Tab Trình duyệt vừa hiện ra.
    func appeared() async {
        await WebTunnel.shared.apply()
        // Có luật trước rồi mới mở trang, không thì trang đầu tiên lọt quảng cáo.
        await blocker.restore()
        #if DEBUG
        if let page = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)["open"] as? String { go(page) }
        #endif
        if !active.showsStart { active.wake() }
        await blocker.prepare()
        refreshRules()
    }

    /// Bộ lọc hoặc công tắc vừa đổi: gắn lại cho các thẻ đang mở. Trang đang xem cần tải lại mới thấy.
    func refreshRules() { tabs.forEach { $0.refreshRules() } }

    // MARK: - Lời nhắc

    static func isPikPakLink(_ address: String) -> Bool {
        let low = address.lowercased()
        return low.hasPrefix("magnet:") || low.hasPrefix("ed2k:") || low.contains("mypikpak.com/s/")
    }

    func sendToPikPak(_ address: String) { pikpakLink = PikPakLink(text: address) }

    /// Trang muốn đi nơi khác: giữ lại, anh bấm vào lời nhắc mới mở.
    func askToLeave(_ address: String, from tab: BrowserTab) {
        guard tab.id == activeId, let url = URL(string: address) else { return }
        let isWeb = address.lowercased().hasPrefix("http")
        let place = isWeb ? WebAddress.host(address) : "một app khác"
        notice = Notice(text: "Đã giữ lại: trang muốn mở \(place). Bấm để mở.") { [weak self] in
            if isWeb { self?.newTab(address) } else { UIApplication.shared.open(url) }
        }
    }
}
