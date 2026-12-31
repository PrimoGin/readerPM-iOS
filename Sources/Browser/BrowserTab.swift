import Observation
import SwiftUI
import UIKit
import WebKit

/// Một video bắt được trên trang.
struct FoundVideo: Identifiable, Equatable {
    enum Kind { case hls, dash, file }

    let url: URL
    var kind: Kind
    /// Trang (hoặc khung) chứa video và tên trình duyệt: máy chủ phim hay đòi đúng hai thứ này.
    let page: String
    let agent: String
    var title: String
    var detail = ""
    var isProtected = false
    /// Mã lỗi khi hỏi thử link từ ngoài trang: tải về hay mở bằng VLC cũng sẽ bị từ chối như vậy.
    var refused: Int?
    var playlist: HLSPlaylist?
    /// Bản chép danh sách trên máy, dùng thay link gốc khi link gốc không đủ.
    var copy: URL?
    /// Các chất lượng yt-dlp tìm thấy, cao nhất đứng trước.
    var choices: [YtDlp.Choice] = []
    /// yt-dlp cho biết máy chủ đòi gì.
    var given: [String: String]?

    /// Địa chỉ để xem và tải.
    var source: URL { copy ?? url }

    var id: URL { url }
    /// Có máy chủ đòi cả Origin, như trình phát của trang vẫn gửi.
    var headers: [String: String] {
        if let given { return given }
        let site = URL(string: page).flatMap { u in u.host.map { (u.scheme ?? "https") + "://" + $0 + (u.port.map { ":\($0)" } ?? "") } }
        return ["Referer": page, "Origin": site ?? "", "User-Agent": agent].filter { !$0.value.isEmpty }
    }
}

/// Một thẻ của trình duyệt.
@MainActor
@Observable
final class BrowserTab: NSObject, Identifiable {
    let id = UUID()
    private(set) var web: WKWebView?
    private(set) var url: String
    private(set) var title: String
    /// Đang ở trang đầu (ô ghim), không hiện trang web.
    private(set) var showsStart: Bool
    private(set) var progress = 0.0
    private(set) var isLoading = false
    private(set) var canGoBack = false
    private(set) var canGoForward = false
    private(set) var failure: String?
    private(set) var videos: [FoundVideo] = []
    /// Phụ đề có sẵn của trang, tiếng Việt đứng đầu.
    private(set) var subtitles: [WebSubtitle] = []
    /// Kiểu tên file đã thấy: hàng chục file cùng kiểu là các mẩu của một luồng HLS, không phải từng phụ đề.
    @ObservationIgnored private var subtitleKinds: [String: Int] = [:]
    @ObservationIgnored private var notSubtitles = Set<String>()
    /// Phim trang đang phát bằng trình phát của nó.
    private(set) var film: PageFilm?
    private(set) var isDesktop = false
    private(set) var blockedPopups = 0
    private(set) var blockedJumps = 0
    /// Số banner trang này tự nhận biết và ẩn.
    private(set) var hiddenBanners = 0
    var picture: UIImage?
    /// Thẻ riêng tư: không ghi lịch sử, cookie nằm riêng và mất khi đóng.
    let isPrivate: Bool
    /// Mở kiểu nguyên bản: app không chèn mã, không chặn gì, không sửa tên trình duyệt. Dành cho trang bị kẹt.
    private(set) var isPlain = false
    /// Đang cuộn xuống: thanh địa chỉ thu lại.
    private(set) var isBarSmall = false
    /// Đang dịch trang này, và các trang cùng máy chủ mở tiếp trong thẻ.
    private(set) var translatesSite = ""
    /// Cỡ chữ của trang đang mở, 1 là như trang gốc.
    private(set) var zoom = 1.0

    @ObservationIgnored weak var browser: BrowserModel?
    @ObservationIgnored var lastUsed = Date()
    @ObservationIgnored private var state: Any?
    @ObservationIgnored private var watchers: [NSKeyValueObservation] = []
    /// Đang trong lượt mở trang do người dùng gây ra; các bước chuyển tiếp của máy chủ được đi qua.
    @ObservationIgnored private var expected = false
    @ObservationIgnored private var seen = Set<URL>()
    /// Trang nhắc tới từng video lúc nào, khi đang ở địa chỉ nào.
    @ObservationIgnored private var noticed: [URL: (date: Date, page: String)] = [:]
    /// Trang vừa đổi địa chỉ mà không tải lại: video thấy trước lúc này là của phim cũ.
    @ObservationIgnored private var turnedAt: Date?
    /// Những lần gần đây trang bị iOS tắt vì hết bộ nhớ.
    @ObservationIgnored private var crashes: [Date] = []
    /// Lần cuối có thêm một video mới.
    @ObservationIgnored private var caughtAt = Date.distantPast
    /// Link từng chất lượng của một danh sách đã có, khỏi hiện trùng.
    @ObservationIgnored private var inner = Set<URL>()
    /// Chữ của các danh sách HLS trang đã nhận.
    @ObservationIgnored private var known: [URL: String] = [:]
    @ObservationIgnored private var filmFrame: WKFrameInfo?
    @ObservationIgnored private var rulesInUse: [ObjectIdentifier] = []
    /// Script chặn quảng cáo đang gắn: cho trang nào, bộ luật nào, và những khung nào đã có luật.
    @ObservationIgnored private var scriptsInUse = ""
    @ObservationIgnored private var scriptHosts = Set<String>()
    /// Địa chỉ đang mở dở, chưa hiện lên thanh địa chỉ.
    @ObservationIgnored private var aim = ""
    @ObservationIgnored private var aimedAt = Date()
    /// Trang đang mở là lượt mở thường (không gửi biểu mẫu, không phải lùi, tiến) nên tự tải lại được.
    @ObservationIgnored private var canRepeat = false
    /// Trang vừa được tự tải lại vì hỏng mạng; hỏng lần nữa thì báo.
    @ObservationIgnored private var repeated = ""
    @ObservationIgnored private var repeats = 0
    /// Những đường đã thử cho trang này.
    @ObservationIgnored private var tried = Set<RouteMemory.Path>()
    /// Lượt mở này có xin HTTP/3 không; bấm link trong trang thì app không xin hộ được.
    @ObservationIgnored private var asksQuic = false
    @ObservationIgnored private var willAskQuic = false
    @ObservationIgnored private var needsQuic = false
    @ObservationIgnored private var isScouting = false
    /// h3, h2…: cách trang gần nhất đã vào.
    @ObservationIgnored private(set) var protocolUsed = ""
    @ObservationIgnored private var shownAt = Date.distantPast
    @ObservationIgnored private var helping = Set<String>()
    /// Trang đã được tự tải lại vì một máy chủ phụ vừa đổi đường.
    @ObservationIgnored private var helped = ""
    /// Máy chủ của khung con → còn đang chờ.
    @ObservationIgnored private var frames: [String: Bool] = [:]
    /// Số kết nối cổng trong máy đã nhận lúc bắt đầu mở trang.
    @ObservationIgnored private var servedBefore = 0
    /// Cửa sổ do trang khác mở ra (thường là đăng nhập): trang mẹ chờ nó trả kết quả.
    @ObservationIgnored private(set) weak var opener: BrowserTab?
    @ObservationIgnored private var isPopup = false
    @ObservationIgnored private var translating: Task<Void, Never>?
    @ObservationIgnored private var lastOffset = 0.0
    @ObservationIgnored private var scrolled = 0.0
    @ObservationIgnored private var barMoved = Date.distantPast

    /// Không có `browser` là thẻ ẩn của `LinkFinder`: câm, không hỏi, không mở gì ra ngoài.
    init(browser: BrowserModel?, url: String = "", title: String = "", isPrivate: Bool = false) {
        self.browser = browser
        self.isPrivate = isPrivate
        self.url = url
        self.title = title
        showsStart = url.isEmpty
    }

    var site: String { WebAddress.site(url) }

    // MARK: - Thức, ngủ

    func wake() {
        lastUsed = Date()
        guard web == nil else { return }
        let config = WKWebViewConfiguration()
        if isPrivate { config.websiteDataStore = PrivateStore.open() }
        build(config)
        if let state {
            expected = true
            applyRules(for: url)
            web?.interactionState = state
            self.state = nil
        } else if !showsStart, let address = URL(string: url) {
            load(address)
        }
    }

    /// Thẻ con do trang mở ra: phải dùng đúng cấu hình WebKit đưa thì hai trang mới nói chuyện được với nhau.
    func adopt(_ config: WKWebViewConfiguration, from parent: BrowserTab) -> WKWebView? {
        opener = parent
        isPopup = true
        isPlain = parent.isPlain
        showsStart = false
        expected = true
        config.userContentController = WKUserContentController()
        build(config)
        return web
    }

    private func build(_ config: WKWebViewConfiguration) {
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = .audio
        config.preferences.isElementFullscreenEnabled = true
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        // Không có phần này nhiều trang nhận ra đây không phải Safari và từ chối phát.
        // Safari ghi đúng số bản iOS đang chạy; ghi số khác thì có trang coi là trình duyệt lạ.
        let system = ProcessInfo.processInfo.operatingSystemVersion
        if !isPlain { config.applicationNameForUserAgent = "Version/\(system.majorVersion).\(system.minorVersion) Mobile/15E148 Safari/604.1" }
        if !isPlain {
            addBasicScripts(config.userContentController)
            config.userContentController.add(ScriptRelay(self), name: "media")
            config.userContentController.add(ScriptRelay(self), contentWorld: PagePlayerScript.world, name: "film")
            config.userContentController.add(ScriptRelay(self), contentWorld: AdPageScript.world, name: "picker")
            config.userContentController.add(ScriptRelay(self), contentWorld: AdPageScript.world, name: "ads")
            config.userContentController.add(ScriptRelay(self), contentWorld: AdPageScript.world, name: "lost")
        }

        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 700), configuration: config)
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.isFindInteractionEnabled = true
        if browser != nil {
            let pull = UIRefreshControl()
            pull.tintColor = UIColor(Palette.accent)
            pull.addTarget(self, action: #selector(pulled), for: .valueChanged)
            web.scrollView.refreshControl = pull
        }
        self.web = web
        rulesInUse = []
        scriptsInUse = ""
        let sync: @Sendable () -> Void = { [weak self] in Task { @MainActor in self?.sync() } }
        watchers = [
            web.observe(\.title) { _, _ in sync() },
            web.observe(\.url) { _, _ in sync() },
            web.observe(\.estimatedProgress) { _, _ in sync() },
            web.observe(\.isLoading) { _, _ in sync() },
            web.observe(\.canGoBack) { _, _ in sync() },
            web.observe(\.canGoForward) { _, _ in sync() },
            web.scrollView.observe(\.contentOffset) { [weak self] _, _ in MainActor.assumeIsolated { self?.moved() } },
        ]
    }

    @objc private func pulled() {
        if !isPicking { reload() }
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            web?.scrollView.refreshControl?.endRefreshing()
        }
    }

    /// Cuộn xuống thì thu thanh địa chỉ, cuộn lên hoặc về đầu trang thì hiện lại.
    private func moved() {
        guard let view = web?.scrollView else { return }
        let y = view.contentOffset.y, step = y - lastOffset
        lastOffset = y
        // Thanh vừa đổi chiều cao thì trang cũng nhích theo: bỏ qua, không thì nó thu ra thu vào.
        guard Date().timeIntervalSince(barMoved) > 0.5 else { return }
        if y < 30 { return showBar() }
        guard Options.shrinksBar, view.isDragging || view.isDecelerating, y < view.contentSize.height - view.bounds.height - 10 else { return }
        scrolled = (step > 0) == (scrolled > 0) ? scrolled + step : step
        if scrolled > 60 && y > 140 && !isBarSmall && !isPicking {
            isBarSmall = true
            barMoved = Date()
        } else if scrolled < -30 { showBar() }
    }

    func showBar() {
        scrolled = 0
        guard isBarSmall else { return }
        isBarSmall = false
        barMoved = Date()
    }

    /// Các script lúc nào cũng có, không dính tới chặn quảng cáo.
    private func addBasicScripts(_ controller: WKUserContentController) {
        controller.addUserScript(
            WKUserScript(source: CheckFrame.outside(CaptureScript.source), injectionTime: .atDocumentStart, forMainFrameOnly: false))
        controller.addUserScript(
            WKUserScript(source: CheckFrame.outside(PagePlayerScript.source), injectionTime: .atDocumentStart, forMainFrameOnly: false,
                         in: PagePlayerScript.world))
        controller.addUserScript(
            WKUserScript(source: CheckFrame.outside(LostFileScript.source), injectionTime: .atDocumentStart, forMainFrameOnly: true, in: AdPageScript.world))
        if browser == nil {
            controller.addUserScript(
                WKUserScript(source: CheckFrame.outside(PagePlayerScript.starter), injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        }
    }

    /// Bỏ trang khỏi bộ nhớ, giữ địa chỉ và đường quay lại.
    func sleep() {
        guard let web else { return }
        state = web.interactionState
        watchers = []
        web.stopLoading()
        web.configuration.userContentController.removeAllScriptMessageHandlers()
        translating?.cancel()
        isBarSmall = false
        web.navigationDelegate = nil
        web.uiDelegate = nil
        web.removeFromSuperview()
        self.web = nil
        film = nil
        filmFrame = nil
    }

    private func sync() {
        guard let web else { return }
        if progress != web.estimatedProgress { progress = web.estimatedProgress }
        let loads = web.isLoading || isScouting
        if isLoading != loads { isLoading = loads }
        if canGoBack != web.canGoBack { canGoBack = web.canGoBack }
        if canGoForward != web.canGoForward { canGoForward = web.canGoForward }
        if let name = web.title, !name.isEmpty, name != title { title = name }
        if let address = web.url?.absoluteString, address != url, address != "about:blank" {
            // Chỉ khác phần sau dấu # thì vẫn là trang đó.
            if address.prefix(while: { $0 != "#" }) != url.prefix(while: { $0 != "#" }) || address.contains("#/") || address.contains("#!") {
                turnedAt = Date()
                // Tin báo video mới có khi tới trước tin đổi địa chỉ.
                if Date().timeIntervalSince(caughtAt) < 3 { dropOldFilm() }
            }
            url = address
            // Trang tự đổi địa chỉ bằng script (không tải lại) cũng tính là đã xem.
            if !web.isLoading { browser?.visited(self) }
        }
    }

    // MARK: - Đi lại

    func open(_ address: URL) {
        showsStart = false
        url = address.absoluteString
        title = ""
        state = nil
        if web == nil { wake() } else { load(address) }
    }

    private func load(_ address: URL) {
        failure = nil
        expected = true
        repeated = ""
        go(address)
    }

    /// Dò đường xong mới đưa địa chỉ cho WebKit: vừa nhận địa chỉ là nó nối trước, nối vào chỗ im lặng thì kẹt cả phút.
    private func go(_ address: URL) {
        let page = address.absoluteString, host = address.host ?? "", tunnel = WebTunnel.shared
        aim = page
        // Trang trước đã gỡ cổng để dùng HTTP/3 thì phải nối lại cổng trước đã, không thì trang này đi thẳng dù đã chọn DNS riêng.
        let isReady = tunnel.isSettled(host) || tunnel.road(host) == .direct
        guard address.scheme == "https", tunnel.setting.isOn, !isReady || tunnel.wentBare else {
            web?.load(request(address))
            return
        }
        isScouting = true
        sync()
        Task {
            await pickRoad(host, asked: false)
            isScouting = false
            defer { sync() }
            guard aim == page, let web else { return }
            expected = true
            web.load(request(address))
        }
    }

    func back() {
        failure = nil
        if canGoBack {
            expected = true
            web?.goBack()
        } else {
            showsStart = true
        }
    }

    func forward() {
        if showsStart && !url.isEmpty {
            showsStart = false
        } else {
            expected = true
            web?.goForward()
        }
    }

    func reload() {
        expected = true
        // Trang vừa hỏng chưa thành trang hiện tại của WebKit, tải lại kiểu thường sẽ ra trang trước đó.
        if failure != nil, let address = URL(string: aim), address.host != nil { return load(address) }
        failure = nil
        repeated = ""
        if web?.url == nil, let address = URL(string: url) { load(address) } else { web?.reload() }
    }

    func goHome() {
        web?.pauseAllMediaPlayback()
        showsStart = true
        showBar()
    }

    /// Mở lại thẻ này không có gì của app chen vào, hoặc trở về kiểu thường.
    func setPlain(_ on: Bool) {
        guard isPlain != on, !showsStart else { return }
        let page = url
        sleep()
        state = nil
        isPlain = on
        rulesInUse = []
        scriptsInUse = ""
        forgetPage()
        url = page
        wake()
    }

    // MARK: - Cỡ chữ

    private static let zoomKey = "web.zoom"

    static func forgetZooms() { UserDefaults.standard.removeObject(forKey: zoomKey) }

    func setZoom(_ value: Double) {
        zoom = min(3, max(0.5, (value * 10).rounded() / 10))
        web?.pageZoom = zoom
        guard !isPrivate else { return }
        var all = UserDefaults.standard.dictionary(forKey: Self.zoomKey) as? [String: Double] ?? [:]
        all[site] = zoom == 1 ? nil : zoom
        UserDefaults.standard.set(all, forKey: Self.zoomKey)
    }

    private func applyZoom() {
        let kept = (UserDefaults.standard.dictionary(forKey: Self.zoomKey) as? [String: Double])?[site] ?? 1
        if zoom != kept { zoom = kept }
        if let web, Double(web.pageZoom) != kept { web.pageZoom = kept }
    }

    // MARK: - Dịch trang, chế độ đọc

    var isTranslating: Bool { !translatesSite.isEmpty && translatesSite == site }

    func setTranslates(_ on: Bool) {
        translatesSite = on ? site : ""
        translating?.cancel()
        if on { translate() } else { web?.evaluateJavaScript("window.__rpmTr&&window.__rpmTr.undo()", in: nil, in: AdPageScript.world) { _ in } }
    }

    /// Dịch phần đang nhìn thấy, rồi cứ hơn một giây xem trang có gì mới (cuộn tới, tải thêm) thì dịch tiếp.
    private func translate() {
        translating?.cancel()
        translating = Task { [weak self] in
            guard await self?.page(PageTranslator.source) as? Bool == true else { return }
            _ = await self?.page("window.__rpmTr.go()")
            var failures = 0
            while !Task.isCancelled {
                guard let self, self.isTranslating else { return }
                let rows = (await self.page("window.__rpmTr?window.__rpmTr.next(3500):[]") as? [[Any]] ?? []).compactMap { row -> (Int, String)? in
                    guard row.count == 2, let id = (row[0] as? NSNumber)?.intValue, let text = row[1] as? String else { return nil }
                    return (id, text)
                }
                guard !rows.isEmpty else {
                    try? await Task.sleep(for: .milliseconds(1200))
                    continue
                }
                do {
                    let done = try await PageTranslator.translate(rows.map(\.1))
                    guard !Task.isCancelled else { return }
                    _ = await self.page(PageTranslator.put(Array(zip(rows.map(\.0), done))))
                    failures = 0
                } catch {
                    guard !Task.isCancelled else { return }
                    // Trả các đoạn này về hàng chờ để lần sau hỏi lại.
                    failures += 1
                    if failures > 2 {
                        self.browser?.notice = BrowserModel.Notice(text: "Chưa dịch được trang: \(errorText(error) ?? "bị ngắt")")
                        self.translatesSite = ""
                        return
                    }
                    _ = await self.page("window.__rpmTr.again()")
                    try? await Task.sleep(for: .seconds(3))
                }
            }
        }
    }

    /// Hỏi trang một câu, trong thế giới riêng của app.
    private func page(_ script: String) async -> Any? {
        guard let web else { return nil }
        return await withCheckedContinuation { done in
            web.evaluateJavaScript(script, in: nil, in: AdPageScript.world) { done.resume(returning: try? $0.get()) }
        }
    }

    func readArticle() async -> ReaderArticle? {
        guard let address = URL(string: url) else { return nil }
        return ReaderArticle(await page(ReaderArticle.script), page: address, isPrivate: isPrivate)
    }

    func setDesktop(_ on: Bool) {
        isDesktop = on
        reload()
    }

    func find() { web?.findInteraction?.presentFindNavigator(showingReplace: false) }

    func takePicture() async {
        guard let web, !showsStart else { return }
        let settings = WKSnapshotConfiguration()
        settings.snapshotWidth = 300
        if let image = try? await web.takeSnapshot(configuration: settings) { picture = image }
    }

    // MARK: - Chặn quảng cáo

    /// Quy tắc gắn theo từng trang: trang được cho phép thì gỡ hết.
    func applyRules(for address: String) {
        guard let web, !isPlain, let blocker = browser?.blocker else { return }
        applyScripts(for: address)
        let wanted = blocker.isActive(on: WebAddress.site(address)) ? blocker.rules : []
        let ids = wanted.map { ObjectIdentifier($0) }
        guard ids != rulesInUse else { return }
        rulesInUse = ids
        let controller = web.configuration.userContentController
        controller.removeAllContentRuleLists()
        wanted.forEach { controller.add($0) }
    }

    /// Bộ luật hay công tắc vừa đổi. Đang mở dở trang khác thì gắn cho trang đó, không phải trang cũ.
    func refreshRules() { applyRules(for: isLoading && !aim.isEmpty ? aim : url) }

    /// Luật chạy bằng script thì gắn theo máy chủ của trang sắp mở, vì script đầu trang không kịp hỏi lại app.
    private func applyScripts(for address: String) {
        guard let web, let blocker = browser?.blocker else { return }
        let site = WebAddress.site(address), host = URL(string: address)?.host?.lowercased() ?? ""
        let on = blocker.isActive(on: site) && !host.isEmpty
        let key = on ? "\(host) \(blocker.stamp)" : ""
        guard key != scriptsInUse else { return }
        scriptsInUse = key
        scriptHosts = []
        let controller = web.configuration.userContentController
        controller.removeAllUserScripts()
        addBasicScripts(controller)
        guard on else { return }
        controller.addUserScript(WKUserScript(source: CheckFrame.outside(AdPageScript.engine(finds: blocker.findsBanners(on: site))),
                                              injectionTime: .atDocumentStart, forMainFrameOnly: false, in: AdPageScript.world))
        addScripts(for: host, isFrame: false)
    }

    /// Khung nhúng của máy chủ khác (trình phát, quảng cáo) có luật riêng thì gắn thêm trước khi nó tải.
    private func addScripts(for host: String, isFrame: Bool) {
        guard let web, let blocker = browser?.blocker, !scriptsInUse.isEmpty, !host.isEmpty, scriptHosts.count < 60,
              scriptHosts.insert(host).inserted else { return }
        let found = blocker.pageRules(host, isFrame: isFrame)
        let controller = web.configuration.userContentController
        if !found.calls.isEmpty {
            controller.addUserScript(WKUserScript(source: CheckFrame.outside(Scriptlets.script(found.calls, host: host)),
                                                  injectionTime: .atDocumentStart, forMainFrameOnly: false))
        }
        if !found.isEmpty {
            controller.addUserScript(WKUserScript(source: AdPageScript.rules(found, host: host),
                                                  injectionTime: .atDocumentStart, forMainFrameOnly: false, in: AdPageScript.world))
        }
    }

    /// Thanh chọn phần tử đang hiện trên trang: nút nổi của app phải nhường chỗ.
    private(set) var isPicking = false

    func startPicking() {
        guard let web, !showsStart, !isPlain else { return }
        showBar()
        isPicking = true
        web.evaluateJavaScript(PickerScript.source, in: nil, in: AdPageScript.world) { [weak self] result in
            if (try? result.get()) as? Bool != true { self?.isPicking = false }
        }
    }

    fileprivate func picked(_ body: Any) {
        guard let info = body as? JSONMap else { return }
        if info.flag("done") { isPicking = false }
        let selector = info.text("hide")
        let place = WebAddress.host(info.text("page")).lowercased()
        // Trang tự gửi tin giả thì cùng lắm ẩn phần tử trên chính trang đó.
        guard !selector.isEmpty, selector.count < 500, !selector.contains("\n"), !place.isEmpty, place == WebAddress.host(url).lowercased(),
              let browser else { return }
        Task {
            await browser.blocker.addOwn(place + "##" + selector)
            browser.refreshRules()
            browser.notice = BrowserModel.Notice(text: browser.blocker.ownError ?? "Đã ẩn, lần sau trang này tự ẩn. Bấm để hoàn tác.") {
                Task {
                    let rest = browser.blocker.ownText.split(whereSeparator: \.isNewline).filter { $0 != place + "##" + selector }
                    await browser.blocker.setOwn(rest.joined(separator: "\n"))
                    browser.refreshRules()
                    self.reload()
                }
            }
        }
    }

    fileprivate func hid(_ body: Any) {
        guard let info = body as? JSONMap, let n = info["n"] as? Int, n > 0 else { return }
        hiddenBanners += min(n, 100)
    }

    // MARK: - Bắt video

    fileprivate func received(_ body: Any) {
        guard let info = body as? JSONMap else { return }
        if info.text("how") == "sub" { return tookSubtitle(info) }
        if info.text("how") == "nosub" {
            // Đọc nội dung mới biết là ảnh xem trước của thanh tua.
            notSubtitles.insert(info.text("url"))
            return subtitles.removeAll { notSubtitles.contains($0.url) }
        }
        let list = info.text("text")
        let link = info.text("url")
        guard let address = link.isEmpty ? SavedPlaylist.save(list) : URL(string: link) else { return }
        if !link.isEmpty && !list.isEmpty { known[address] = list }
        guard !inner.contains(address) else { return }
        // Mỗi video được báo vài lần (lúc hỏi, lúc có trả lời, lúc có chữ). Lần sau trên cùng trang mà tính là mới thì mạng chậm
        // sẽ làm phim cũ trông như của phim mới; chỉ tính khi trang đã đổi địa chỉ.
        if noticed[address] == nil || turnedAt != nil || noticed[address]?.page != info.text("page") { noticed[address] = (Date(), info.text("page")) }
        // Lần đầu tưởng là file thường, sau mới thấy nội dung là HLS: sửa lại dòng cũ.
        if seen.contains(address) {
            if info.text("type").lowercased().contains("mpegurl"),
               let i = videos.firstIndex(where: { $0.url == address }), videos[i].kind == .file || videos[i].playlist == nil {
                videos[i].kind = .hls
                videos[i].title = "HLS"
                let video = videos[i]
                Task { await probe(video) }
            }
            return
        }
        // YouTube tải phim từng mẩu nhỏ, không phải một file.
        guard address.host?.hasSuffix("googlevideo.com") != true else { return }
        dropOldFilm()
        caughtAt = Date()
        if videos.count >= Self.mostVideos { videos.remove(at: Self.leastUseful(videos)) }
        seen.insert(address)
        if address.scheme == "https", let host = address.host?.lowercased(), WebAddress.site(address.absoluteString) != site { Task { await rescue(host) } }
        let path = address.path.lowercased()
        let type = info.text("type").lowercased()
        let kind: FoundVideo.Kind
        if type.contains("mpegurl") || path.hasSuffix(".m3u8") || address.absoluteString.lowercased().contains(".m3u8") {
            kind = .hls
        } else if type.contains("dash") || path.hasSuffix(".mpd") {
            kind = .dash
        } else {
            kind = .file
        }
        let ext = address.pathExtension.uppercased()
        let name = kind == .hls ? "HLS" : kind == .dash ? "DASH" : (ext.isEmpty || ext.count > 4 ? "Video" : ext)
        let page = info.text("page")
        let video = FoundVideo(url: address, kind: kind, page: page.hasPrefix("http") ? page : url,
                               agent: info.text("ua"), title: name, detail: address.isFileURL ? "Lấy từ trang" : address.host ?? "")
        videos.insert(video, at: 0)
        Task { await probe(video) }
    }

    private static let mostVideos = 20

    /// Trang đổi phim mà không tải lại: có video mới thì bỏ các video và phụ đề của phim trước. Chưa có gì mới thì cứ giữ,
    /// vì nhiều trang đổi địa chỉ mà vẫn là phim đó. Video bắt được ngay trước lúc đổi địa chỉ vài giây là của phim mới.
    private func dropOldFilm() {
        guard let turnedAt else { return }
        self.turnedAt = nil
        let old = videos.filter { (noticed[$0.url]?.date ?? .distantPast) < turnedAt.addingTimeInterval(-3) }
        guard !old.isEmpty else { return }
        let gone = Set(old.map(\.url))
        videos.removeAll { gone.contains($0.url) }
        seen.subtract(gone)
        let theirs = Set(old.flatMap { $0.playlist?.subtitles ?? [] }.map(\.url))
        subtitles.removeAll { theirs.contains($0.url) }
    }

    /// Đủ chỗ rồi thì bỏ dòng ít có khả năng là phim nhất: bị từ chối, rồi file lẻ cũ nhất, rồi dòng cũ nhất.
    static func leastUseful(_ all: [FoundVideo]) -> Int {
        all.lastIndex { $0.refused != nil || $0.detail.contains("không phải phim") }
            ?? all.lastIndex { $0.kind == .file && $0.given == nil } ?? all.count - 1
    }

    private func tookSubtitle(_ info: JSONMap) {
        let text = info.text("text"), address = info.text("url")
        guard text.isEmpty || WebSubtitles.isSpeech(text) else { return }
        let url = address.isEmpty ? WebSubtitles.made(text) : address
        guard !notSubtitles.contains(url), URL(string: url).map({ !inner.contains($0) }) ?? false, address.range(of: #"thumb|sprite|storyboard"#, options: [.regularExpression, .caseInsensitive]) == nil else { return }
        let kind = (URL(string: url)?.path ?? url).replacingOccurrences(of: #"\d+"#, with: "#", options: .regularExpression)
        let new = WebSubtitle(url: url, name: String(info.text("name").prefix(60)), language: String(info.text("lang").prefix(12)))
        if let i = subtitles.firstIndex(where: { $0.url == url }) {
            if !text.isEmpty { WebSubtitles.remember(text, for: url) }
            if !new.name.isEmpty { subtitles[i].name = new.name }
            if !new.language.isEmpty { subtitles[i].language = new.language }
            return
        }
        // Một nhóm tên chỉ khác con số, quá tám file mà không file nào có nhãn.
        subtitleKinds[kind, default: 0] += 1
        if subtitleKinds[kind, default: 0] > 8 && new.name.isEmpty && new.language.isEmpty {
            subtitles.removeAll { $0.name.isEmpty && $0.language.isEmpty && (URL(string: $0.url)?.path ?? "").replacingOccurrences(of: #"\d+"#, with: "#", options: .regularExpression) == kind }
            return
        }
        if !text.isEmpty { WebSubtitles.remember(text, for: url) }
        addSubtitles([new])
    }

    private func addSubtitles(_ new: [WebSubtitle]) {
        let fresh = new.filter { one in !subtitles.contains { $0.url == one.url } }
        guard !fresh.isEmpty, subtitles.count < 60 else { return }
        subtitles = (subtitles + fresh).enumerated().sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }.map(\.element)
    }

    /// Đọc trước chất lượng, độ dài, dung lượng để anh biết link nào là phim.
    private func probe(_ video: FoundVideo) async {
        var headers = video.headers
        if let cookie = await WebCookies.header(for: video.url) { headers["Cookie"] = cookie }
        var result = video
        switch video.kind {
        case .hls:
            do {
                var list = try await HLSPlaylist.read(video.url, headers: headers, known: known)
                if list.isLive && !list.isProtected {
                    result.detail = "Đang xem có phải phát trực tiếp không"
                    if let i = videos.firstIndex(where: { $0.url == video.url }) { videos[i] = result }
                    if await !HLSPlaylist.stillGrowing(list, video.url, headers: headers, known: known) {
                        list.isLive = false
                        result.copy = list.complete.flatMap { SavedPlaylist.save($0) }
                    }
                } else if list.fromPage {
                    result.copy = list.complete.flatMap { SavedPlaylist.save($0) }
                }
                if video.given == nil { result.title = list.title } // yt-dlp đã cho tên phim
                result.detail = list.detail
                result.isProtected = list.isProtected
                result.playlist = list
                addSubtitles(list.subtitles)
                let own = Set(list.variants.map(\.url) + list.subtitles.compactMap { URL(string: $0.url) })
                inner.formUnion(own)
                videos.removeAll { own.contains($0.url) && $0.url != video.url }
            } catch {
                result.detail = "Chưa đọc được danh sách phim (\(errorText(error) ?? "bị ngắt")). Anh vẫn thử được."
            }
        case .file:
            guard let head = try? await DownloadNet.head(video.url, headers) else { break }
            if head.isHLS {
                result.kind = .hls
                result.title = "HLS"
                if let i = videos.firstIndex(where: { $0.url == video.url }) { videos[i] = result }
                return await probe(result)
            }
            let size = head.size ?? head.response.expectedContentLength
            if [401, 403, 404, 410].contains(head.status) {
                result.refused = head.status
                break
            }
            if size > 0 { result.detail = PikPakFile.sizeText(size) }
            if head.isNotFilm || (size > 0 && size < 500_000) { result.detail += " · có thể không phải phim" }
        case .dash:
            break
        }
        // Trong lúc hỏi, dòng này có thể vừa được sửa thành HLS: đừng ghi đè.
        if let i = videos.firstIndex(where: { $0.url == video.url }), videos[i].kind == result.kind { videos[i] = result }
    }

    // MARK: - Trình phát của trang

    fileprivate func filmMoved(_ message: WKScriptMessage) {
        guard let new = PageFilm(message.body) else { return }
        let frame = message.frameInfo
        // Khung khác báo phim ngắn hơn: thường là quảng cáo xen giữa, chỉ nhận khi phim cũ không còn.
        if let film, let old = filmFrame, new.weight < film.weight {
            Task {
                let still = await askFilm("state", 0, old)
                self.film = still ?? new
                if still == nil { filmFrame = frame }
            }
            return
        }
        film = new
        filmFrame = frame
    }

    /// Bấm hộ một nút của trình phát trên trang.
    func command(_ name: String, _ value: Double = 0) {
        Task { await send(name, value) }
    }

    @discardableResult
    func send(_ name: String, _ value: Double = 0) async -> Bool {
        guard let frame = filmFrame, let new = await askFilm(name, value, frame) else { return false }
        film = new
        return true
    }

    func refreshFilm() async {
        guard let frame = filmFrame else { return }
        let new = await askFilm("state", 0, frame)
        guard filmFrame === frame else { return }
        film = new
        if new == nil { filmFrame = nil }
    }

    private func askFilm(_ name: String, _ value: Double, _ frame: WKFrameInfo) async -> PageFilm? {
        guard let web else { return nil }
        return await withCheckedContinuation { done in
            web.evaluateJavaScript(PagePlayerScript.command(name, value), in: frame, in: PagePlayerScript.world) { result in
                done.resume(returning: PageFilm(try? result.get()))
            }
        }
    }

    /// Đang nhờ yt-dlp đọc trang.
    private(set) var isReading = false
    private(set) var readingNote: String?

    /// Đọc trang bằng yt-dlp, dùng khi trình duyệt không bắt được hoặc bắt nhầm.
    func readWithYtDlp() async {
        guard !isReading, url.hasPrefix("http") else { return }
        let page = url
        isReading = true
        readingNote = nil
        defer { isReading = false }
        do {
            let films = try await YtDlp.shared.extract(page, referer: page, cookies: await YtDlp.cookies(for: page))
            guard page == url else { return }
            var found: [FoundVideo] = []
            for film in films {
                let name = film.title.isEmpty ? "yt-dlp" : film.title
                let length = film.seconds > 0 ? "Dài " + PikPakFile.durationText(Int64(film.seconds)) : "yt-dlp tìm thấy"
                for list in film.lists {
                    guard let link = URL(string: list.url) else { continue }
                    found.append(FoundVideo(url: link, kind: .hls, page: page, agent: "", title: name, detail: length, given: list.headers))
                }
                if let best = film.choices.first, let link = URL(string: best.url) {
                    var video = FoundVideo(url: link, kind: .file, page: page, agent: "", title: name, given: best.headers)
                    video.detail = ([length] + film.choices.prefix(4).map(\.label)).joined(separator: " · ")
                    video.choices = film.choices
                    found.append(video)
                }
            }
            if found.isEmpty {
                readingNote = films.contains { $0.locked } ? "Phim này có khoá bản quyền, app không phát được."
                    : "yt-dlp không thấy phim nào trên trang này."
                return
            }
            let links = Set(found.map(\.url))
            videos.removeAll { links.contains($0.url) }
            videos.insert(contentsOf: found, at: 0)
            seen.formUnion(links)
            for link in links { noticed[link] = (Date(), url) }
            for video in found where video.kind == .hls { await probe(video) }
        } catch {
            readingNote = errorText(error) ?? "Bị ngắt."
        }
    }

    private func forgetPage() {
        isPicking = false
        readingNote = nil
        videos = []
        subtitles = []
        subtitleKinds = [:]
        notSubtitles = []
        film = nil
        filmFrame = nil
        seen = []
        noticed = [:]
        turnedAt = nil
        caughtAt = .distantPast
        inner = []
        known = [:]
        blockedPopups = 0
        blockedJumps = 0
        hiddenBanners = 0
        showBar()
    }
}

/// WebKit giữ chặt nơi nhận tin; đi qua lớp này để thẻ đóng là được giải phóng.
private final class ScriptRelay: NSObject, WKScriptMessageHandler {
    private weak var tab: BrowserTab?
    init(_ tab: BrowserTab) { self.tab = tab }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        switch message.name {
        case "picker": tab?.picked(message.body)
        case "film": tab?.filmMoved(message)
        case "ads": tab?.hid(message.body)
        case "lost": tab?.fileLost(message.body)
        default: tab?.received(message.body)
        }
    }
}

// MARK: - Luật mở trang

extension BrowserTab: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        preferences.preferredContentMode = isDesktop ? .desktop : .mobile
        guard let target = action.request.url, let scheme = target.scheme?.lowercased() else { return (.cancel, preferences) }
        let address = target.absoluteString
        let inBrowser = ["http", "https", "about", "data", "blob", "javascript"].contains(scheme)
        guard let frame = action.targetFrame else { return (.allow, preferences) } // cửa sổ mới: createWebViewWith lo
        guard frame.isMainFrame else {
            if inBrowser { addScripts(for: target.host?.lowercased() ?? "", isFrame: true) }
            if scheme == "https" { watchFrame(target.host?.lowercased() ?? "") }
            return (inBrowser ? .allow : .cancel, preferences)
        }

        if BrowserModel.isPikPakLink(address) {
            browser?.sendToPikPak(address)
            return (.cancel, preferences)
        }
        if action.shouldPerformDownload, browser != nil {
            // Trang tự tạo file thì để WebKit lưu; có link thật thì đưa qua tab Tải về để tải tiếp được.
            guard scheme.hasPrefix("http"), action.request.httpMethod == "GET" else { return (.download, preferences) }
            offer(target, name: target.lastPathComponent)
            return (.cancel, preferences)
        }
        if !inBrowser {
            browser?.askToLeave(address, from: self)
            return (.cancel, preferences)
        }
        // Tự nhảy sang trang khác mà không ai bấm link: thường là quảng cáo, giữ lại hỏi.
        if action.navigationType == .other && !expected && scheme.hasPrefix("http") && browser?.guardsJumps ?? true
            && !isPopup && !isPlain && !url.isEmpty && WebAddress.site(address) != site {
            blockedJumps += 1
            browser?.askToLeave(address, from: self)
            return (.cancel, preferences)
        }
        expected = true
        aim = address
        aimedAt = Date()
        servedBefore = WebTunnel.shared.served
        canRepeat = action.request.httpMethod == "GET" && ![.backForward, .formResubmitted].contains(action.navigationType)
        asksQuic = willAskQuic
        willAskQuic = false
        frames = [:]
        applyRules(for: address)
        if scheme == "https", let host = target.host?.lowercased() {
            await pickRoad(host, asked: asksQuic)
            // Lúc dò đường, trang này đã có thể được thay bằng trang khác.
            guard aim == address else { return (.cancel, preferences) }
            servedBefore = WebTunnel.shared.served
        }
        return (.allow, preferences)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if !response.isForMainFrame, let host = response.response.url?.host?.lowercased() { frames[host] = false }
        let isAttachment = ((response.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition") ?? "").lowercased().hasPrefix("attachment")
        if response.canShowMIMEType && !(isAttachment && response.isForMainFrame) { return .allow }
        guard browser != nil, let file = response.response.url else { return .cancel }
        if response.isForMainFrame { expected = false }
        guard file.scheme?.hasPrefix("http") == true else { return .download }
        guard response.isForMainFrame || isAttachment else { return .cancel }
        // File chỉ có sau khi gửi biểu mẫu: xin lại bằng link là ra thứ khác.
        if response.isForMainFrame && !canRepeat { return .download }
        offer(file, name: response.response.suggestedFilename ?? file.lastPathComponent)
        return .cancel
    }

    private func offer(_ file: URL, name: String) {
        let name = name.isEmpty ? file.host ?? "Tệp" : name
        let job = DownloadJob(name: name, kind: .file, url: file, headers: ["Referer": url])
        if Options.asksBeforeWebDownload || browser?.onDownload == nil {
            browser?.notice = BrowserModel.Notice(text: "Trang đưa file “\(name)”. Bấm để tải về máy.") { [weak self] in
                self?.browser?.onDownload?(job)
            }
        } else {
            browser?.onDownload?(job)
            browser?.notice = BrowserModel.Notice(text: "Đang tải “\(name)” ở tab Tải về.")
        }
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        expected = false
        WebDownloads.shared.take(download, for: browser)
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        WebDownloads.shared.take(download, for: browser)
    }

    /// Trang bảo vệ bằng hộp tên và mật khẩu của trình duyệt (router, trang quản lý NAS). Chứng chỉ thì để iOS tự xét.
    func webView(_ webView: WKWebView, didReceive challenge: URLAuthenticationChallenge,
                 completionHandler: @escaping @MainActor (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let space = challenge.protectionSpace
        let kinds = [NSURLAuthenticationMethodHTTPBasic, NSURLAuthenticationMethodHTTPDigest, NSURLAuthenticationMethodNTLM]
        guard kinds.contains(space.authenticationMethod), !space.isProxy() else { return completionHandler(.performDefaultHandling, nil) }
        guard browser != nil, challenge.previousFailureCount < 4, let host = Self.top(of: webView) else { return completionHandler(.cancelAuthenticationChallenge, nil) }
        var text = "\(space.host) hỏi tên và mật khẩu."
        if !space.receivesCredentialSecurely { text += " Trang này không mã hoá, chỉ nên nhập khi đang ở mạng nhà." }
        let box = UIAlertController(title: challenge.previousFailureCount > 0 ? "Chưa đúng, nhập lại" : "Đăng nhập", message: text, preferredStyle: .alert)
        box.addTextField {
            $0.placeholder = "Tên"
            $0.textContentType = .username
            $0.autocapitalizationType = .none
            $0.autocorrectionType = .no
        }
        box.addTextField {
            $0.placeholder = "Mật khẩu"
            $0.textContentType = .password
            $0.isSecureTextEntry = true
        }
        box.addAction(UIAlertAction(title: "Huỷ", style: .cancel) { _ in completionHandler(.cancelAuthenticationChallenge, nil) })
        box.addAction(UIAlertAction(title: "Vào", style: .default) { [weak box] _ in
            let typed = box?.textFields?.map { $0.text ?? "" } ?? ["", ""]
            completionHandler(.useCredential, URLCredential(user: typed[0], password: typed[1], persistence: .forSession))
        })
        host.present(box, animated: true)
    }

    /// Màn đang nằm trên cùng, để hiện hộp hỏi. `nil` là đang có hộp khác.
    fileprivate static func top(of web: WKWebView) -> UIViewController? {
        var host = web.window?.rootViewController
        while let next = host?.presentedViewController { host = next }
        guard let host, !host.isBeingDismissed, !(host is UIAlertController) else { return nil }
        return host
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        expected = false
        failure = nil
        repeated = ""
        shownAt = Date()
        logPage("bắt đầu hiện")
        translating?.cancel()
        forgetPage()
        sync()
        applyZoom()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        sync()
        browser?.visited(self)
        if isTranslating { translate() }
        Task {
            // Trang vào bằng gì: chỗ duy nhất biết được là hỏi chính trang đó.
            guard let used = try? await webView.evaluateJavaScript("(performance.getEntriesByType('navigation')[0]||{}).nextHopProtocol||''",
                                                                   contentWorld: AdPageScript.world) as? String, !used.isEmpty else { return }
            protocolUsed = used
            logPage("tải xong bằng \(["h3": "HTTP/3", "h2": "HTTP/2", "http/1.1": "HTTP/1.1"][used] ?? used)\(WebTunnel.shared.leads(webView.url?.host ?? "") ? ", qua cổng" : ", đi thẳng")")
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        expected = false
        let e = error as NSError
        // Huỷ giữa chừng, hoặc trang bị giữ lại để hỏi.
        if e.code == NSURLErrorCancelled || (e.domain == "WebKitErrorDomain" && e.code == 102) { return }
        if e.domain == "WebKitErrorDomain" && e.code == 104 {
            failure = "Trang này nằm trong danh sách chặn quảng cáo."
            return
        }
        logPage("HỎNG: \(e.domain) \(e.code)")
        if recover(e) { return }
        failure = (errorText(error) ?? e.localizedDescription) + " (mã \(e.code))"
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        let e = error as NSError
        if e.code != NSURLErrorCancelled { logPage("đứt giữa chừng: \(e.domain) \(e.code)") }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // Trang quá nặng thì tải lại cũng hỏng: ba lần trong hai phút là thôi, không quay vòng mãi.
        crashes = crashes.filter { Date().timeIntervalSince($0) < 120 } + [Date()]
        guard crashes.count < 3 else {
            logPage("iOS tắt trang vì hết bộ nhớ, đã tải lại hai lần")
            crashes = []
            failure = "Trang này nặng quá nên iPhone cứ tắt nó. Anh bấm tải lại để thử nữa."
            return
        }
        logPage("iOS tắt trang vì hết bộ nhớ, đang tải lại")
        reload()
    }

    private func logPage(_ text: String) {
        guard !isPrivate, let host = URL(string: aim)?.host else { return }
        NetLog.shared.add("TRANG \(host) \(text), sau \(Int(Date().timeIntervalSince(aimedAt) * 1000)) ms")
    }

    /// Hỏng vì đường nối thì tự tải lại bằng đường khác. Đi thẳng hỏng: xin HTTP/3, rồi qua cổng trong máy. Qua cổng hỏng:
    /// kiểm lại cổng, thử các kiểu tách, cuối cùng đi thẳng. Mỗi đường một lần cho mỗi lượt mở trang.
    private func recover(_ e: NSError) -> Bool {
        let tunnel = WebTunnel.shared
        guard canRepeat, !tunnel.isOffline, let address = URL(string: aim), let host = address.host else { return false }
        if repeated != aim {
            repeated = aim
            repeats = 0
            tried = []
        }
        // Cổng vừa thấy một kiểu tách bị cắt giữa lúc bắt tay: mỗi lượt tải lại là một kiểu khác, cho đi hết các kiểu.
        let isCut = tunnel.routes.wasCut(host, since: aimedAt)
        let missing = [NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed]
        let broken = [NSURLErrorCannotConnectToHost, NSURLErrorNetworkConnectionLost, NSURLErrorTimedOut]
        let forged = [NSURLErrorServerCertificateUntrusted, NSURLErrorServerCertificateHasUnknownRoot, NSURLErrorServerCertificateHasBadDate,
                      NSURLErrorServerCertificateNotYetValid, NSURLErrorSecureConnectionFailed]
        // 310: WebKit không nối được tới cổng trong máy.
        guard isCut || (missing + broken + forged).contains(e.code) || e.code == 310 else { return false }

        if tunnel.leads(host) {
            if tunnel.routes.wasRefused(host, since: aimedAt) { return giveUp() }
            // Cổng trong máy không thấy kết nối nào của trang này: lỗi nằm giữa trình duyệt và cổng, nên được thử thêm.
            let isUnseen = tunnel.served == servedBefore
            let isOver = tunnel.routes.wasLost(host, since: aimedAt)
            if !isOver, repeats < (isCut ? 8 : isUnseen ? 3 : 1), isCut || !forged.contains(e.code) || tunnel.distrust(host) {
                repeats += 1
                let turn = repeats
                again(address) {
                    if isCut { await tunnel.apply() } else if turn > 1 { await tunnel.rescueBrowser(goesDirect: turn > 2) } else { await tunnel.apply(again: true) }
                }
                return true
            }
            guard tried.insert(.direct).inserted else { return giveUp() }
            tunnel.routes.mark(WebAddress.site(aim), .direct)
            tunnel.forgetRoad(host)
            NetLog.shared.add("\(host): qua cổng không vào được, thử đi thẳng")
            again(address) { await tunnel.apply() }
            return true
        }

        tried.insert(.direct)
        if !asksQuic && !tunnel.routes.wasLost(host, since: aimedAt) && e.code != NSURLErrorTimedOut && address.scheme == "https" {
            // Đường dò được lúc trước không còn đúng.
            tunnel.forgetRoad(host)
            needsQuic = true
            again(address) {}
            return true
        }
        if tunnel.setting.rescues && tried.insert(.bypass).inserted {
            tunnel.routes.mark(WebAddress.site(aim), .bypass)
            // DNS của máy không biết trang này hoặc đưa địa chỉ giả thì hỏi DNS khác luôn.
            if (missing + forged).contains(e.code) { _ = tunnel.distrust(host) }
            NetLog.shared.add("\(host): đi thẳng không vào được, thử qua cổng trong máy")
            repeats = 0
            again(address) { await tunnel.apply() }
            return true
        }
        return giveUp()
    }

    /// Đường nào cũng hỏng: lần mở sau bắt đầu lại từ đầu.
    private func giveUp() -> Bool {
        WebTunnel.shared.routes.mark(WebAddress.site(aim), nil)
        WebTunnel.shared.forgetRoad(URL(string: aim)?.host ?? "")
        WebTunnel.shared.refresh()
        return false
    }

    private func again(_ address: URL, _ prepare: @escaping @MainActor () async -> Void) {
        let page = aim
        Task { [weak self] in
            await prepare()
            try? await Task.sleep(for: .milliseconds(300))
            guard let self, let web = self.web, self.aim == page, !web.isLoading else { return }
            self.expected = true
            self.go(address)
        }
    }

    /// Xin HTTP/3 ngay từ đầu khi cần: bình thường WebKit phải nối TCP một lần mới biết trang có HTTP/3, mà có mạng cắt
    /// đúng lần TCP đó.
    private func request(_ address: URL) -> URLRequest {
        var request = URLRequest(url: address)
        let host = address.host ?? ""
        willAskQuic = address.scheme == "https" && !WebTunnel.shared.leads(host) && (needsQuic || QuicHint.knows(host))
        needsQuic = false
        request.assumesHTTP3Capable = willAskQuic
        return request
    }

    /// Chọn đường cho trang chính trước khi WebKit nối.
    private func pickRoad(_ host: String, asked: Bool) async {
        let tunnel = WebTunnel.shared
        guard tunnel.setting.isOn, !WebTunnel.isLocal(host) else { return }
        guard !tunnel.isSettled(host) else {
            guard tunnel.wentBare else { return }
            tunnel.setBare(false)
            try? await Task.sleep(for: .milliseconds(100))
            return
        }
        switch await tunnel.scout(host) {
        case .direct, .none: tunnel.setBare(false)
        case .quic:
            tunnel.setBare(true)
            if !asked && !QuicHint.knows(host) { _ = await QuicHint.give(host) }
        case .bypass:
            tunnel.routes.mark(WebAddress.site("https://" + host), tunnel.setting.rescues ? .bypass : nil)
            tunnel.setBare(false)
            await tunnel.apply()
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// Khung con không hiện sau 8 giây: có thể máy chủ của nó bị chặn, vì WebKit không báo lỗi của khung con.
    private func watchFrame(_ host: String) {
        guard !host.isEmpty, WebTunnel.shared.setting.rescues, frames.count < 12, frames[host] == nil, WebAddress.site("https://" + host) != site else { return }
        frames[host] = true
        let page = url
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard let self, self.url == page, self.frames[host] == true else { return }
            await self.rescue(host)
        }
    }

    private func rescue(_ host: String) async {
        let page = url, start = Date()
        guard !WebTunnel.shared.leads(host), helping.insert(host).inserted else { return }
        defer { helping.remove(host) }
        switch await WebTunnel.shared.scout(host) {
        case .direct, .none: return
        case .quic:
            guard !QuicHint.knows(host) else { return }
            if !WebTunnel.shared.leads(URL(string: url)?.host ?? "") { WebTunnel.shared.setBare(true) }
            guard await QuicHint.give(host) else { return }
        case .bypass:
            WebTunnel.shared.routes.mark(host, .bypass)
            await WebTunnel.shared.apply()
        }
        guard url == page else { return }
        // Trang vừa mở, chưa ai đọc gì thì tải lại luôn; mỗi trang một lần.
        if helped != page && Date().timeIntervalSince(shownAt) < 12 && Date().timeIntervalSince(start) < 10 {
            helped = page
            return reload()
        }
        browser?.notice = BrowserModel.Notice(text: "Mạng này chặn \(host), app đã đổi đường. Bấm để tải lại trang.") { [weak self] in self?.reload() }
    }

    /// Chỉ xét máy chủ cùng tên miền gốc với trang: file của nơi khác hỏng thường là quảng cáo đã bị chặn.
    fileprivate func fileLost(_ body: Any) {
        guard let host = body as? String, WebAddress.site("https://" + host) == site else { return }
        Task { await rescue(host) }
    }
}

extension BrowserTab: WKUIDelegate {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let address = action.request.url?.absoluteString ?? "", isBlank = address.isEmpty || address == "about:blank"
        if BrowserModel.isPikPakLink(address) {
            browser?.sendToPikPak(address)
            return nil
        }
        // Cửa sổ đăng nhập phải là cửa sổ thật thì trang mẹ mới nhận được kết quả.
        if let browser, isPlain || !browser.guardsJumps || browser.opensPopups(site) || (!isBlank && WebAddress.isLogin(address)),
           isBlank || address.hasPrefix("http") {
            return browser.popup(from: self, address: isBlank ? "" : address, configuration)
        }
        if isBlank {
            blockedPopups += 1
            let place = site
            browser?.notice = BrowserModel.Notice(text: "Đã giữ lại một cửa sổ của trang. Bấm để cho \(place) mở cửa sổ, rồi bấm lại nút trên trang.") { [weak self] in
                self?.browser?.setOpensPopups(true, site: place)
            }
        } else if action.navigationType == .linkActivated && WebAddress.site(address) == site {
            browser?.newTab(address)
        } else if browser?.guardsJumps == true || !address.hasPrefix("http") {
            blockedPopups += 1
            browser?.askToLeave(address, from: self)
        } else {
            browser?.newTab(address)
        }
        return nil
    }

    /// Cửa sổ đăng nhập làm xong thì tự đóng.
    func webViewDidClose(_ webView: WKWebView) {
        guard isPopup else { return }
        browser?.close(self, keeps: false)
    }

    func webView(_ webView: WKWebView, contextMenuConfigurationForElement element: WKContextMenuElementInfo,
                 completionHandler: @escaping @MainActor (UIContextMenuConfiguration?) -> Void) {
        guard let link = element.linkURL?.absoluteString, link.hasPrefix("http") else {
            completionHandler(nil)
            return
        }
        completionHandler(UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] suggested in
            let front = UIAction(title: "Mở trong thẻ mới", image: UIImage(systemName: "plus.square.on.square")) { _ in
                self?.browser?.newTab(link)
            }
            let behind = UIAction(title: "Mở thẻ mới ở nền", image: UIImage(systemName: "square.on.square")) { _ in
                self?.browser?.newTab(link, inBackground: true)
            }
            return UIMenu(children: [front, behind] + suggested)
        })
    }

    // Không trả lời các hộp này thì trang đứng yên chờ.

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async {
        _ = await ask(webView, message, field: nil, canCancel: false)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await ask(webView, message, field: nil, canCancel: true) != nil
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo) async -> String? {
        await ask(webView, prompt, field: defaultText ?? "", canCancel: true)
    }

    /// `nil` là bấm Huỷ, hoặc không hiện được hộp.
    private func ask(_ web: WKWebView, _ message: String, field: String?, canCancel: Bool) async -> String? {
        if browser == nil { return nil }
        guard let host = Self.top(of: web) else { return nil }
        return await withCheckedContinuation { done in
            let box = UIAlertController(title: WebAddress.host(url), message: String(message.prefix(600)),
                                        preferredStyle: .alert)
            if let field { box.addTextField { $0.text = field } }
            if canCancel {
                box.addAction(UIAlertAction(title: "Huỷ", style: .cancel) { _ in done.resume(returning: nil) })
            }
            box.addAction(UIAlertAction(title: "Đồng ý", style: .default) { [weak box] _ in
                done.resume(returning: box?.textFields?.first?.text ?? "")
            })
            host.present(box, animated: true)
        }
    }
}
