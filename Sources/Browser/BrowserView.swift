import SwiftUI
import WebKit

/// Tab Trình duyệt (minh hoạ số 2).
struct BrowserView: View {
    @Environment(PikPakModel.self) private var pikpak
    @Environment(NasModel.self) private var nas
    @Environment(Playback.self) private var playback
    @Environment(DownloadManager.self) private var downloads
    @Environment(\.scenePhase) private var scenePhase
    @Environment(BrowserModel.self) private var browser
    @State private var text = ""
    @State private var sheet: Sheet?
    @State private var showsTabs = false
    @State private var article: ReaderArticle?
    @FocusState private var typing: Bool

    private enum Sheet: String, Identifiable {
        case videos, history, blocker
        var id: String { rawValue }
    }

    var body: some View {
        let tab = browser.active
        VStack(spacing: 0) {
            if tab.isBarSmall && !typing && !tab.showsStart { smallBar(tab) } else { bar(tab) }
            ZStack(alignment: .bottom) {
                Palette.background
                if let web = tab.web, !tab.showsStart {
                    WebContainer(web: web).ignoresSafeArea(.keyboard, edges: .bottom)
                }
                if tab.showsStart { StartPage(browser: browser) }
                if let failure = tab.failure, !tab.showsStart { failed(failure, tab) }
                // Bàn phím iOS 26 bo góc, thấy trang web trắng ở hai góc sau nó.
                if typing { Palette.background.ignoresSafeArea(.keyboard, edges: .bottom) }
                if typing { AddressSuggestions(browser: browser, text: text, choose: go, fill: { text = $0 + " " }) }
                if !typing && !tab.isPicking { overlays(tab) }
            }
        }
        .background(Palette.tabBar.ignoresSafeArea()) // cả dải dưới thanh tab, không thì ra đen hoặc trắng của máy
        .animation(.easeOut(duration: 0.2), value: tab.isBarSmall)
        .fullScreenCover(item: $article) { text in ReaderScreen(article: text) { browser.newTab($0.absoluteString) } }
        .task {
            await browser.appeared()
            #if DEBUG
            if CommandLine.arguments.contains("--ytdlp") {
                try? await Task.sleep(for: .seconds(8))
                sheet = .videos
                await browser.active.readWithYtDlp()
            }
            #endif
        }
        .onAppear {
            ScreenOrientation.setBase(.allButUpsideDown)
            browser.onDownload = { downloads.add($0) }
        }
        .onChange(of: downloads.pageToOpen, initial: true) {
            guard let page = downloads.pageToOpen else { return }
            downloads.pageToOpen = nil
            browser.show(page)
        }
        .onDisappear {
            ScreenOrientation.setBase(.portrait)
            // Đang xem cửa sổ nhỏ thì cứ để phát tiếp khi sang tab khác.
            if browser.active.film?.isFloating != true { browser.active.web?.pauseAllMediaPlayback() }
        }
        .onChange(of: scenePhase) { if scenePhase == .background { browser.remember() } }
        .onChange(of: typing) { if typing { text = tab.showsStart ? "" : tab.url } }
        .onChange(of: browser.blocker.rules) { browser.refreshRules() }
        .onChange(of: browser.blocker.stamp) { browser.refreshRules() }
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
            // Bấm vào thanh địa chỉ là chọn hết, gõ đè luôn.
            // Lúc tin này tới thì `typing` chưa kịp đổi và chữ còn được gán lại, nên nhận ra ô bằng kiểu bàn phím rồi chờ một nhịp.
            guard let field = note.object as? UITextField, field.keyboardType == .webSearch else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(80))
                guard field.isFirstResponder else { return }
                field.selectedTextRange = field.textRange(from: field.beginningOfDocument, to: field.endOfDocument)
            }
        }
        .sheet(item: $sheet) { which in
            switch which {
            case .videos: VideosSheet(tab: tab, play: { play($0, tab) }, download: { download($0, $1, tab) },
                                      downloadChoice: { download($0, $1, tab) }, onPage: { onPage($0, tab) })
            case .history: HistorySheet(browser: browser)
            case .blocker: BlockerSheet(browser: browser)
            }
        }
        .sheet(item: Binding(get: { shareIn(browser.pikpakLink) == nil ? browser.pikpakLink : nil }, set: { browser.pikpakLink = $0 })) { link in
            if pikpak.isLoggedIn || (nas.torrentServer != nil && link.text.lowercased().hasPrefix("magnet:")) {
                AddLinksSheet(initial: link.text) {}
            } else {
                ContentUnavailableView("Chưa đăng nhập PikPak", systemImage: "person.crop.circle.badge.xmark",
                                       description: Text("Anh đăng nhập ở tab Thư viện rồi bấm lại link này nhé."))
                    .presentationDetents([.medium])
            }
        }
        .onChange(of: browser.pikpakLink?.id) {
            guard let share = shareIn(browser.pikpakLink) else { return }
            browser.pikpakLink = nil
            pikpak.openShare(share)
        }
        .fullScreenCover(isPresented: $showsTabs) { TabsGrid(browser: browser) }
    }

    /// Link chia sẻ PikPak thì mở ở Thư viện, không hiện bảng thêm link.
    private func shareIn(_ link: BrowserModel.PikPakLink?) -> PikPakShare? {
        guard pikpak.isLoggedIn, let link else { return nil }
        return PastedLinks(link.text).shares.first
    }

    // MARK: - Thanh địa chỉ

    /// Thanh lúc đang cuộn xuống: chỉ còn tên trang, chạm vào là hiện đủ.
    private func smallBar(_ tab: BrowserTab) -> some View {
        Button { tab.showBar() } label: {
            Text(WebAddress.host(tab.url))
                .font(.caption)
                .foregroundStyle(Palette.textMuted)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(Palette.tabBar)
        .accessibilityLabel("Hiện thanh địa chỉ")
    }

    /// Chạm: bật, tắt chặn quảng cáo cho trang này. Giữ tay: mở bảng đầy đủ.
    private func shield(_ tab: BrowserTab) -> some View {
        let isOn = !tab.isPlain && browser.blocker.isActive(on: tab.site)
        return Image(systemName: isOn ? "shield" : "shield.slash")
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(isOn ? Palette.tabActive : Palette.textMuted)
            .frame(width: 40, height: 44)
            .contentShape(Rectangle())
            .onTapGesture {
                if tab.isPlain { browser.notice = BrowserModel.Notice(text: "Trang đang mở kiểu nguyên bản nên app không chặn gì.") } else { browser.toggleBlocking() }
            }
            .onLongPressGesture(minimumDuration: 0.4) {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                sheet = .blocker
            }
            .accessibilityElement()
            .accessibilityLabel(isOn ? "Đang chặn quảng cáo trên trang này" : "Không chặn quảng cáo trên trang này")
            .accessibilityHint("Chạm để đổi, giữ để mở bảng đầy đủ")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { browser.toggleBlocking() }
            .accessibilityAction(named: "Mở bảng chặn quảng cáo") { sheet = .blocker }
    }

    private func bar(_ tab: BrowserTab) -> some View {
        // Đang xem trang: ô chỉ hiện tên trang, bấm vào mới hiện cả địa chỉ để sửa.
        let showsHost = !typing && !tab.showsStart
        return VStack(spacing: 0) {
            HStack(spacing: 4) {
                if !typing {
                    icon("chevron.left", "Quay lại") { tab.back() }
                        .disabled(tab.showsStart)
                }
                HStack(spacing: 4) {
                    if showsHost { shield(tab) }
                    TextField("", text: $text, prompt: Text(showsHost ? "" : "Tìm hoặc nhập địa chỉ").foregroundStyle(Palette.textMuted))
                        .focused($typing)
                        .keyboardType(.webSearch)
                        .submitLabel(.go)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit { go(text) }
                        // Chữ trong suốt chứ không dùng opacity(0): ô trong suốt hẳn thì iOS không cho bấm vào.
                        .foregroundStyle(showsHost ? Color.clear : Palette.text)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .overlay(alignment: .leading) {
                            if showsHost {
                                HStack(spacing: 5) {
                                    if tab.isPrivate { Image(systemName: "eyeglasses").font(.footnote).accessibilityLabel("Thẻ riêng tư") }
                                    Text(WebAddress.host(tab.url)).lineLimit(1)
                                }
                                .allowsHitTesting(false)
                            }
                        }
                        .accessibilityLabel("Địa chỉ trang")
                    if typing && !text.isEmpty {
                        // Như Safari: xoá hết chữ, bàn phím vẫn mở để gõ tiếp.
                        Button { text = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(Palette.textMuted)
                                .frame(width: 40, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Xoá chữ")
                    }
                    if !typing && !tab.showsStart {
                        let pinned = browser.store.isPinned(tab.url)
                        Button { browser.store.togglePin(tab.url, title: tab.title) } label: {
                            Image(systemName: pinned ? "star.fill" : "star")
                                .foregroundStyle(pinned ? Palette.tabActive : Palette.textMuted)
                                .frame(width: 36, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(pinned ? "Bỏ ghim trang" : "Ghim trang")
                    }
                }
                .padding(.leading, showsHost ? 2 : 14)
                .padding(.trailing, 4)
                .frame(height: 44)
                .background(tab.isPrivate ? Color.black.opacity(0.45) : Palette.surface, in: RoundedRectangle(cornerRadius: 14))
                .contentShape(Rectangle())
                .onTapGesture { typing = true }
                if typing {
                    Button { typing = false } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 17, weight: .medium))
                            .frame(width: 44, height: 44)
                            .background(Palette.surface, in: Circle())
                            .contentShape(Circle())
                    }
                    .padding(.leading, 4)
                    .accessibilityLabel("Thôi nhập địa chỉ")
                } else {
                    Button {
                        Task {
                            await tab.takePicture()
                            showsTabs = true
                        }
                    } label: {
                        Text("\(browser.tabs.count)")
                            .font(.footnote.weight(.bold))
                            .frame(width: 24, height: 24)
                            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(lineWidth: 1.8))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Các thẻ, đang mở \(browser.tabs.count)")
                    menu(tab)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            ProgressView(value: min(1, max(0, tab.progress)))
                .progressViewStyle(.linear)
                .tint(Palette.accent)
                .opacity(tab.isLoading && !tab.showsStart ? 1 : 0)
                .frame(height: 2)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.text)
        .background(Palette.tabBar)
    }

    private func menu(_ tab: BrowserTab) -> some View {
        let page = !tab.showsStart
        return Menu {
            if page {
                Button("Tải lại", systemImage: "arrow.clockwise") { tab.reload() }
            }
            Button("Tiến", systemImage: "chevron.right") { tab.forward() }
                .disabled(page ? !tab.canGoForward : tab.url.isEmpty)
            if page {
                Button("Tìm video bằng yt-dlp", systemImage: "wand.and.stars") {
                    sheet = .videos
                    Task { await tab.readWithYtDlp() }
                }
                Button("Chọn phần tử để ẩn", systemImage: "eye.slash") { tab.startPicking() }
                Button("Tìm trong trang", systemImage: "magnifyingglass") { tab.find() }
                Button("Chế độ đọc", systemImage: "doc.plaintext") {
                    Task {
                        if let found = await tab.readArticle() { article = found } else {
                            browser.notice = BrowserModel.Notice(text: "Trang này không có bài viết để đọc riêng.")
                        }
                    }
                }
                Toggle("Dịch sang tiếng Việt", systemImage: "character.book.closed",
                       isOn: Binding(get: { tab.isTranslating }, set: {
                           tab.setTranslates($0)
                           if $0 { browser.notice = BrowserModel.Notice(text: "Đang dịch. Chữ trên trang được gửi tới Google để dịch.") }
                       }))
                Menu("Cỡ chữ \(Int((tab.zoom * 100).rounded()))%", systemImage: "textformat.size") {
                    Button("To hơn", systemImage: "plus.magnifyingglass") { tab.setZoom(tab.zoom + 0.1) }
                    Button("Nhỏ hơn", systemImage: "minus.magnifyingglass") { tab.setZoom(tab.zoom - 0.1) }
                    Button("Như trang gốc", systemImage: "arrow.uturn.backward") { tab.setZoom(1) }
                }
                .menuActionDismissBehavior(.disabled)
                Toggle("Trang cho máy tính", systemImage: "desktopcomputer",
                       isOn: Binding(get: { tab.isDesktop }, set: { tab.setDesktop($0) }))
                Toggle("Mở kiểu nguyên bản", systemImage: "lifepreserver",
                       isOn: Binding(get: { tab.isPlain }, set: {
                           tab.setPlain($0)
                           browser.notice = BrowserModel.Notice(text: $0 ? "Trang chạy như trình duyệt trơn: không chặn quảng cáo, không bắt video." : "Đã về kiểu thường.")
                       }))
                if let url = URL(string: tab.url) {
                    ShareLink(item: url) { Label("Chia sẻ", systemImage: "square.and.arrow.up") }
                    Button("Mở bằng Safari", systemImage: "safari") { UIApplication.shared.open(url) }
                }
                Divider()
                Button("Trang đầu", systemImage: "house") { tab.goHome() }
            }
            Button("Thẻ mới", systemImage: "plus") { browser.newTab(isPrivate: false) }
            Button("Thẻ riêng tư mới", systemImage: "eyeglasses") { browser.newTab(isPrivate: true) }
            if !browser.closed.isEmpty { Button("Mở lại thẻ vừa đóng", systemImage: "arrow.uturn.left") { browser.reopen() } }
            Button("Lịch sử", systemImage: "clock") { sheet = .history }
            Button("Chặn quảng cáo", systemImage: "shield") { sheet = .blocker }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 19, weight: .medium))
                .frame(width: 40, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Thêm")
    }

    private func icon(_ name: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 19, weight: .medium))
                .frame(width: 40, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }

    private func go(_ typed: String) {
        typing = false
        browser.go(typed)
    }

    // MARK: - Trên trang

    @ViewBuilder private func overlays(_ tab: BrowserTab) -> some View {
        VStack(alignment: .trailing, spacing: 10) {
            if (!tab.videos.isEmpty || tab.film != nil) && !tab.showsStart {
                HStack(spacing: 10) {
                    if tab.film?.canFull == true {
                        Button { onPage("full", tab) } label: {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.body.weight(.semibold))
                                .frame(width: 48, height: 48)
                                .background(Palette.surfaceRaised, in: Circle())
                                .shadow(color: Palette.shade(0.4), radius: 8, y: 3)
                        }
                        .accessibilityLabel("Xem toàn màn hình")
                    }
                    Button { sheet = .videos } label: {
                        Label(tab.videos.isEmpty ? "Phim" : "\(tab.videos.count) video", systemImage: "play.fill")
                            .font(.body.weight(.semibold))
                            .padding(.horizontal, 20)
                            .frame(minHeight: 48)
                            .accentPlate(in: Capsule())
                            .shadow(color: Palette.shade(0.4), radius: 8, y: 3)
                    }
                    .accessibilityLabel(tab.videos.isEmpty ? "Điều khiển phim trên trang" : "Tìm thấy \(tab.videos.count) video")
                }
                .foregroundStyle(Palette.text)
            }
            if let notice = browser.notice {
                HStack(spacing: 4) {
                    Button {
                        browser.notice = nil
                        notice.action?()
                    } label: {
                        Text(notice.text)
                            .font(.subheadline)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    icon("xmark", "Đóng lời nhắc") { browser.notice = nil }
                }
                .padding(.leading, 16)
                .foregroundStyle(Palette.text)
                .background(Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 16))
                .shadow(color: Palette.shade(0.4), radius: 8, y: 3)
                .task(id: notice.id) {
                    try? await Task.sleep(for: .seconds(7))
                    if !Task.isCancelled && browser.notice?.id == notice.id { browser.notice = nil }
                }
            }
        }
        .buttonStyle(.plain)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private func failed(_ text: String, _ tab: BrowserTab) -> some View {
        VStack(spacing: 14) {
            Text("Chưa mở được trang").font(.headline)
            Text(text).font(.subheadline).foregroundStyle(Palette.textMuted).multilineTextAlignment(.center)
            Button("Tải lại") { tab.reload() }
                .font(.body.weight(.semibold))
                .padding(.horizontal, 26)
                .frame(minHeight: 48)
                .accentPlate(in: Capsule())
                .buttonStyle(.plain)
            if NetLog.isOn {
                Button("Sao chép nhật ký mạng") {
                    Task {
                        UIPasteboard.general.string = NetLog.heading + (await NetLog.shared.text(NetLogScreen.size))
                        browser.notice = BrowserModel.Notice(text: "Đã chép nhật ký mạng.")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(Palette.tabActive)
                .frame(minHeight: 44)
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(Palette.text)
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.background)
    }

    private func download(_ video: FoundVideo, _ quality: HLSPlaylist.Variant?, _ tab: BrowserTab) {
        let title = tab.title.isEmpty ? WebAddress.host(tab.url) : tab.title
        let best = quality ?? video.playlist?.variants.first
        downloads.add(DownloadJob(name: DownloadManager.safe(title.replacingOccurrences(of: ".", with: " ")),
                                  kind: video.kind == .hls ? .hls : .file,
                                  // Có bản chép thì bản chép đã là chất lượng cao nhất, trừ khi anh chọn chất lượng khác.
                                  url: video.copy != nil && best == video.playlist?.variants.first ? video.source : best?.url ?? video.url,
                                  audio: best?.audio, headers: video.headers, page: URL(string: tab.url)))
        keepSubtitles(title, video, tab)
        sheet = nil
        browser.notice = BrowserModel.Notice(text: "Đã thêm vào tab Tải về.")
    }

    private func download(_ video: FoundVideo, _ choice: YtDlp.Choice, _ tab: BrowserTab) {
        guard let link = URL(string: choice.url) else { return }
        downloads.add(DownloadJob(name: DownloadManager.safe(video.title.replacingOccurrences(of: ".", with: " ")), kind: .file,
                                  url: link, audio: URL(string: choice.audio), headers: choice.headers, page: URL(string: tab.url), size: choice.size))
        keepSubtitles(video.title, video, tab)
        sheet = nil
        browser.notice = BrowserModel.Notice(text: "Đã thêm vào tab Tải về.")
    }

    /// Phụ đề của trang tải luôn cùng phim, để lúc xem không cần mạng.
    private func keepSubtitles(_ title: String, _ video: FoundVideo, _ tab: BrowserTab) {
        let all = tab.subtitles, film = DownloadManager.safe(title.replacingOccurrences(of: ".", with: " "))
        guard !all.isEmpty else { return }
        Task {
            let count = await WebSubtitles.keep(all, headers: video.headers, film: film)
            if count > 0 { Toasts.shared.show("Đã cất \(count) phụ đề của trang cho phim này") }
        }
    }

    /// Phóng to hoặc thu nhỏ bằng trình phát của trang.
    private func onPage(_ command: String, _ tab: BrowserTab) {
        let waits = sheet != nil
        sheet = nil
        Task {
            if waits { try? await Task.sleep(for: .seconds(0.6)) }
            if await !tab.send(command) {
                browser.notice = BrowserModel.Notice(text: "Trang chưa cho làm việc này. Anh bấm phát phim trên trang rồi thử lại.")
            }
        }
    }

    private func play(_ video: FoundVideo, _ tab: BrowserTab) {
        sheet = nil
        tab.web?.pauseAllMediaPlayback()
        let name = tab.title.isEmpty ? WebAddress.host(tab.url) : tab.title
        Task {
            // Chờ tấm này trượt xuống xong mới mở trình phát, mở chồng thì iOS bỏ qua.
            try? await Task.sleep(for: .seconds(0.6))
            playback.play(PlayItem(source: .web, fileId: video.source.absoluteString, folderId: "", name: name,
                                   headers: video.headers, isHLS: video.kind == .hls,
                                   audio: video.choices.first?.audio, subs: tab.subtitles.isEmpty ? nil : Array(tab.subtitles.prefix(20))), folder: [])
        }
    }
}

/// Đặt trang của thẻ đang chọn vào màn hình; đổi thẻ thì tráo trang, không tải lại.
private struct WebContainer: UIViewRepresentable {
    let web: WKWebView

    func makeUIView(context: Context) -> UIView { UIView() }

    func updateUIView(_ box: UIView, context: Context) {
        // Trang đang phóng to toàn màn hình thì WebKit giữ nó ở cửa sổ khác, đừng giành lại.
        guard web.superview !== box, web.fullscreenState == .notInFullscreen else { return }
        box.subviews.forEach { $0.removeFromSuperview() }
        web.frame = box.bounds
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        box.addSubview(web)
    }
}

/// Trang đầu: các ô đã ghim và trang vừa xem.
private struct StartPage: View {
    let browser: BrowserModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if browser.active.isPrivate {
                    Label("Thẻ riêng tư", systemImage: "eyeglasses").font(.headline)
                    Text("App không ghi lịch sử, và quên hết đăng nhập khi anh đóng thẻ riêng tư cuối cùng. File tải về vẫn ở lại máy. Nhật ký mạng trong Cài đặt vẫn có thể ghi tên máy chủ.")
                        .font(.subheadline)
                        .foregroundStyle(Palette.textMuted)
                }
                if browser.store.pins.isEmpty {
                    Text("Gõ địa chỉ hoặc từ khoá vào thanh trên cùng. Bấm ngôi sao để ghim trang vào đây.")
                        .foregroundStyle(Palette.textMuted)
                } else {
                    Text("Đã ghim").font(.headline)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 16) {
                        ForEach(browser.store.pins) { page in pin(page) }
                    }
                }
                if !browser.active.isPrivate && !browser.store.history.isEmpty && !Privacy.shared.isOn {
                    Text("Vừa xem").font(.headline)
                    VStack(spacing: 0) {
                        ForEach(browser.store.history.prefix(8)) { page in
                            Button { browser.go(page.url) } label: { PageRow(page: page) }
                        }
                    }
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .background(Palette.background)
    }

    private func pin(_ page: WebPage) -> some View {
        Button { browser.go(page.url) } label: {
            VStack(spacing: 6) {
                Text(page.host.prefix(1).uppercased())
                    .font(.title2.bold())
                    .frame(width: 52, height: 52)
                    .background(Palette.thumb, in: RoundedRectangle(cornerRadius: 16))
                Text(page.name).font(.caption).lineLimit(2).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, alignment: .top)
            .contentShape(Rectangle())
        }
        .contextMenu {
            Button("Bỏ ghim", systemImage: "star.slash", role: .destructive) {
                browser.store.togglePin(page.url, title: page.title)
            }
        }
    }
}

private struct PageRow: View {
    let page: WebPage
    var symbol = "clock"

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(Palette.textMuted).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(page.name).lineLimit(1)
                Text(page.host).font(.footnote).foregroundStyle(Palette.textMuted).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }
}

/// Gợi ý khi đang gõ: thẻ đang mở, trang ghim, lịch sử, trang tìm kiếm.
private struct AddressSuggestions: View {
    let browser: BrowserModel
    let text: String
    let choose: (String) -> Void
    /// Đưa chữ lên thanh địa chỉ để gõ thêm, chưa tìm.
    let fill: (String) -> Void

    @State private var ideas: [String] = []

    private var query: String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return t == browser.active.url ? "" : t
    }

    var body: some View {
        let q = query
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !q.isEmpty {
                    line("Tìm “\(q)” trên \(Options.searchesDuck ? "DuckDuckGo" : "Google")", "magnifyingglass") { search(q) }
                    ForEach(ideas, id: \.self) { idea in
                        HStack(spacing: 0) {
                            line(idea, "magnifyingglass") { search(idea) }
                            Button { fill(idea) } label: {
                                Image(systemName: "arrow.up.left.circle").font(.system(size: 21)).foregroundStyle(Palette.textMuted)
                                    .frame(width: 44, height: 48).contentShape(Rectangle())
                            }
                            .accessibilityLabel("Đưa “\(idea)” lên thanh địa chỉ")
                        }
                    }
                }
                ForEach(browser.tabs.filter { !$0.showsStart && $0.id != browser.activeId && fits(q, $0.title, $0.url) }.prefix(3)) { tab in
                    Button { choose(""); browser.select(tab) } label: {
                        PageRow(page: WebPage(url: tab.url, title: tab.title), symbol: "square.on.square")
                    }
                }
                ForEach(browser.store.pins.filter { fits(q, $0.title, $0.url) }.prefix(6)) { page in
                    Button { choose(page.url) } label: { PageRow(page: page, symbol: "star") }
                }
                ForEach(browser.store.history.filter { fits(q, $0.title, $0.url) }.prefix(12)) { page in
                    Button { choose(page.url) } label: { PageRow(page: page) }
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.text)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading) // chưa có gợi ý nào thì nền vẫn phủ hết trang
        }
        .scrollDismissesKeyboard(.never)
        .background(Palette.background)
        .task(id: q) {
            ideas = []
            guard q.count > 1, !q.contains("://") else { return }
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let found = await WebAddress.suggestions(q)
            if !Task.isCancelled { ideas = found }
        }
    }

    private func search(_ words: String) { choose(WebAddress.search(words)?.absoluteString ?? words) }

    private func fits(_ q: String, _ title: String, _ url: String) -> Bool {
        q.isEmpty || SearchIndex.fold(title).contains(SearchIndex.fold(q)) || url.lowercased().contains(q.lowercased())
    }

    private func line(_ text: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(Palette.textMuted).frame(width: 24)
                Text(text).lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
    }
}

/// Lưới các thẻ đang mở.
private struct TabsGrid: View {
    let browser: BrowserModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)], spacing: 14) {
                    ForEach(browser.tabs) { tab in card(tab) }
                }
                .padding(16)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("\(browser.tabs.count) thẻ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Đóng hết") { browser.closeAll(); dismiss() } }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if !browser.closed.isEmpty {
                        Menu("Thẻ vừa đóng", systemImage: "arrow.uturn.left") {
                            ForEach(browser.closed.reversed()) { page in
                                Button(page.name) { browser.reopen(page); dismiss() }
                            }
                        }
                    }
                    Button("Thẻ riêng tư mới", systemImage: "eyeglasses") { browser.newTab(isPrivate: true); dismiss() }
                    Button("Thẻ mới", systemImage: "plus") { browser.newTab(isPrivate: false); dismiss() }
                    Button("Xong") { dismiss() }
                }
            }
        }
        .tint(Palette.tabActive)
    }

    private func card(_ tab: BrowserTab) -> some View {
        let name = tab.showsStart ? "Trang đầu" : tab.title.isEmpty ? WebAddress.host(tab.url) : tab.title
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                if tab.isPrivate { Image(systemName: "eyeglasses").font(.footnote).padding(.trailing, 5).accessibilityLabel("Riêng tư") }
                Text(name).font(.footnote.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 0)
                Button { browser.close(tab) } label: {
                    Image(systemName: "xmark").font(.footnote.bold()).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Đóng thẻ \(name)")
            }
            .padding(.leading, 12)
            Button { browser.select(tab); dismiss() } label: {
                ZStack {
                    Palette.surface
                    if let picture = tab.picture, !tab.showsStart {
                        Image(uiImage: picture).resizable().scaledToFill()
                    } else {
                        Image(systemName: tab.showsStart ? "house" : "globe").font(.largeTitle).foregroundStyle(Palette.textMuted)
                    }
                }
                .frame(height: 190, alignment: .top)
                .frame(maxWidth: .infinity)
                .clipped()
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Mở thẻ \(name)")
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.text)
        .background(Palette.surfaceRaised)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16)
            .strokeBorder(tab.id == browser.activeId ? Palette.accent : .clear, lineWidth: 2))
    }
}

/// Bảng "Tìm thấy N video".
private struct VideosSheet: View {
    let tab: BrowserTab
    let play: (FoundVideo) -> Void
    let download: (FoundVideo, HLSPlaylist.Variant?) -> Void
    let downloadChoice: (FoundVideo, YtDlp.Choice) -> Void
    let onPage: (String) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let film = tab.film {
                    PageFilmCard(tab: tab, film: film, goFull: { onPage("full") }, goFloating: { onPage("float") })
                }
                Text(tab.videos.isEmpty ? "Chưa thấy link video" : "Tìm thấy \(tab.videos.count) video").font(.title3.bold())
                if !tab.subtitles.isEmpty {
                    Label("Có phụ đề của trang: " + tab.subtitles.prefix(4).map(\.title).joined(separator: ", ") + (tab.subtitles.count > 4 ? " và \(tab.subtitles.count - 4) bản nữa" : ""),
                          systemImage: "captions.bubble")
                        .font(.subheadline)
                        .foregroundStyle(Palette.accent2)
                }
                ForEach(tab.videos) { video in card(video) }
                Button { Task { await tab.readWithYtDlp() } } label: {
                    HStack(spacing: 10) {
                        if tab.isReading { ProgressView().tint(Palette.text) }
                        Text(tab.isReading ? "yt-dlp đang đọc trang, có thể mất nửa phút" : "Không đúng video? Đọc trang bằng yt-dlp")
                            .font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
                }
                .disabled(tab.isReading)
                if let note = tab.readingNote { Text(note).font(.subheadline).foregroundStyle(Palette.tabActive) }
                Text("Có nhiều link thì phim thường là link dài nhất. Chưa thấy phim thì anh bấm phát trên trang rồi mở lại bảng này.")
                    .font(.footnote)
                    .foregroundStyle(Palette.textMuted)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.text)
            .padding(20)
            .padding(.top, 8)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.surface)
    }

    private func card(_ video: FoundVideo) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(video.title).font(.body.weight(.semibold))
                if !video.detail.isEmpty {
                    Text(video.detail).font(.footnote).foregroundStyle(Palette.textMuted)
                }
            }
            if let status = video.refused {
                Text("Chỉ xem được trong trang. Máy chủ không cho mở link này từ ngoài (mã \(status)), nên không tải về hay xem bằng VLC được. "
                    + (tab.film == nil ? "Anh bấm phát phim trên trang rồi mở lại bảng này để có nút toàn màn hình." : "Anh dùng bộ nút ở trên để xem."))
                    .font(.footnote)
                    .foregroundStyle(Palette.tabActive)
            } else {
                HStack(spacing: 10) {
                    Button { play(video) } label: { button("Xem ngay", Palette.accentButton) }
                        .disabled(video.isProtected)
                        .opacity(video.isProtected ? 0.4 : 1)
                    downloadButton(video)
                        .disabled(!canDownload(video))
                        .opacity(canDownload(video) ? 1 : 0.4)
                }
            }
        }
        .padding(14)
        .background(Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 16))
        .contextMenu {
            Button("Chép link", systemImage: "doc.on.doc") { UIPasteboard.general.url = video.url }
        }
    }

    /// DASH phải ghép hình với tiếng bằng công cụ app chưa có.
    private func canDownload(_ video: FoundVideo) -> Bool {
        !video.isProtected && video.kind != .dash && video.playlist?.isLive != true
    }

    /// Nhiều chất lượng thì hỏi chọn, một chất lượng thì tải luôn.
    @ViewBuilder private func downloadButton(_ video: FoundVideo) -> some View {
        if !video.choices.isEmpty {
            Menu {
                ForEach(video.choices, id: \.url) { choice in
                    Button(choice.label + (choice.size > 0 ? " · " + PikPakFile.sizeText(choice.size) : "")) { downloadChoice(video, choice) }
                }
            } label: { button("Tải về", Palette.thumb) }
        } else if let variants = video.playlist?.variants, variants.count > 1 {
            Menu {
                ForEach(variants, id: \.url) { quality in
                    Button(quality.label) { download(video, quality) }
                }
            } label: { button("Tải về", Palette.thumb) }
        } else {
            Button { download(video, nil) } label: { button("Tải về", Palette.thumb) }
        }
    }

    private func button(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Palette.ink(on: color))
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(color, in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct HistorySheet: View {
    let browser: BrowserModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirms = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(browser.store.history) { page in
                    Button { browser.go(page.url); dismiss() } label: {
                        HStack {
                            PageRow(page: page)
                            Text(Calendar.current.isDateInToday(page.date)
                                ? page.date.formatted(date: .omitted, time: .shortened)
                                : page.date.formatted(date: .numeric, time: .omitted))
                                .font(.footnote)
                                .foregroundStyle(Palette.textMuted)
                        }
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Palette.surface)
                    .swipeActions { Button("Xoá", role: .destructive) { browser.store.forget(page.url) } }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.background.ignoresSafeArea())
            .overlay {
                if browser.store.history.isEmpty {
                    Text("Chưa có trang nào").foregroundStyle(Palette.textMuted)
                }
            }
            .navigationTitle("Lịch sử")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Xoá hết") { confirms = true }.disabled(browser.store.history.isEmpty)
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Xong") { dismiss() } }
            }
            .asksFirst("Xoá toàn bộ lịch sử?", isPresented: $confirms, titleVisibility: .visible) {
                Button("Xoá hết", role: .destructive) { browser.store.clearHistory() }
                Button("Huỷ", role: .cancel) {}
            }
        }
        .tint(Palette.tabActive)
    }
}

private struct BlockerSheet: View {
    let browser: BrowserModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            BlockerScreen(browser: browser, tab: browser.active)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } } }
        }
        .tint(Palette.tabActive)
    }
}

/// Bảng chặn quảng cáo. Mở từ Cài đặt thì không có `tab`, chỉ hiện phần dùng chung cho mọi trang.
struct BlockerScreen: View {
    let browser: BrowserModel
    let tab: BrowserTab?
    @State private var newLink = ""

    var body: some View {
        @Bindable var blocker = browser.blocker
        @Bindable var model = browser
        let page = tab.flatMap { $0.showsStart ? nil : $0 }
        List {
            Group {
            Section {
                Toggle("Chặn quảng cáo", isOn: $blocker.isOn)
                if let page, blocker.isOn {
                    Toggle("Chặn trên \(page.site)", isOn: Binding(
                        get: { !blocker.allowedSites.contains(page.site) },
                        set: { blocker.setAllowed(!$0, site: page.site); reload() }))
                }
                if blocker.isOn {
                    Toggle("Tự nhận biết banner quảng cáo", isOn: $blocker.findsBanners)
                    if let page, blocker.findsBanners, blocker.isActive(on: page.site) {
                        Toggle("Tự ẩn banner trên \(page.site)", isOn: Binding(
                            get: { blocker.findsBanners(on: page.site) },
                            set: { blocker.setFindsBanners($0, site: page.site); reload() }))
                    }
                }
                Toggle("Chặn cửa sổ bật lên và chuyển trang lạ", isOn: $model.guardsJumps)
                if let page, model.guardsJumps {
                    Toggle("Cho \(page.site) mở cửa sổ con", isOn: Binding(
                        get: { model.opensPopups(page.site) }, set: { model.setOpensPopups($0, site: page.site) }))
                }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if tab == nil { Text("Muốn tắt riêng một trang: mở trang đó trong trình duyệt, bấm ⋯ rồi chọn Chặn quảng cáo.") }
                    if let page, page.blockedPopups + page.blockedJumps > 0 {
                        Text("Trang này: đã giữ \(page.blockedPopups) cửa sổ và \(page.blockedJumps) lần chuyển trang.")
                    }
                    if let page, page.hiddenBanners > 0 {
                        Text("Trang này: đã tự ẩn \(page.hiddenBanners) banner. Ẩn nhầm phần không phải quảng cáo thì tắt “Tự ẩn banner trên \(page.site)”.")
                    }
                }
            }
            Section {
                ForEach(AdBlocker.sources) { source in
                    Toggle(isOn: Binding(get: { blocker.picked.contains(source.id) },
                                         set: { blocker.setPicked($0, source.id) })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(source.name)
                            Text(source.note).font(.footnote).foregroundStyle(Palette.textMuted)
                        }
                    }
                }
                ForEach(blocker.links, id: \.self) { link in
                    Text(link).font(.subheadline).lineLimit(2).truncationMode(.middle)
                }
                .onDelete { places in places.map { blocker.links[$0] }.forEach(blocker.removeLink) }
                HStack {
                    TextField("Thêm danh sách bằng link", text: $newLink)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .clearable($newLink)
                    Button("Thêm") { if blocker.addLink(newLink) { newLink = "" } }
                        .disabled(!newLink.hasPrefix("http"))
                }
                Button { Task { await blocker.update() } } label: {
                    HStack {
                        Text(blocker.busy ?? "Cập nhật bộ lọc")
                        Spacer()
                        if blocker.busy != nil { ProgressView() }
                    }
                }
                .disabled(blocker.busy != nil)
            } header: {
                Text("Bộ lọc")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let error = blocker.error { Text(error).foregroundStyle(Palette.tabActive) }
                    if let date = blocker.updated, !blocker.rules.isEmpty {
                        Text("\(blocker.count) quy tắc, cập nhật \(date.formatted(date: .numeric, time: .shortened)). App tự làm mới mỗi tuần.")
                        if blocker.refused > 0 { Text("iPhone không nhận \(blocker.refused) quy tắc.") }
                    }
                    Text("Đổi danh sách xong thì bấm Cập nhật bộ lọc. Vuốt sang trái để bỏ một link.")
                }
            }
            Section {
                NavigationLink("Quy tắc riêng (\(blocker.ownCount))") { OwnRules(browser: browser) }
                if let page, blocker.ownCount(on: WebAddress.host(page.url)) > 0 {
                    Button("Hiện lại \(blocker.ownCount(on: WebAddress.host(page.url))) phần tử đã ẩn trên trang này") {
                        Task {
                            await blocker.removeOwn(on: WebAddress.host(page.url))
                            reload()
                        }
                    }
                }
            } footer: {
                Text("Muốn ẩn quảng cáo còn sót: mở menu ⋯ của trang, chọn “Chọn phần tử để ẩn”.")
            }
            }
            .listRowBackground(Palette.surface)
            .listRowSeparatorTint(Palette.border)
        }
        .tint(Palette.tabActive).toggleStyle(LucianSwitch())
        .scrollContentBackground(.hidden)
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("Chặn quảng cáo")
        .navigationBarTitleDisplayMode(.inline)
        .task { await blocker.restore() }
        .onChange(of: blocker.isOn) { reload() }
        .onChange(of: blocker.findsBanners) { reload() }
    }

    /// Đang ở Cài đặt thì chỉ gắn luật mới; trang nào đang mở, lần tải sau mới thấy.
    private func reload() {
        browser.refreshRules()
        if let tab, !tab.showsStart { tab.reload() }
    }
}

/// Sửa quy tắc riêng, cú pháp uBlock.
private struct OwnRules: View {
    let browser: BrowserModel
    @State private var text = ""
    @State private var saving = false
    @State private var note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Mỗi dòng một quy tắc kiểu uBlock, ví dụ ||quangcao.com^ để chặn máy chủ, hoặc trang.com##.banner để ẩn phần tử.")
                .font(.footnote)
                .foregroundStyle(Palette.textMuted)
            TextEditor(text: $text)
                .font(.callout.monospaced())
                .scrollContentBackground(.hidden)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .padding(10)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
            if let note { Text(note).font(.subheadline).foregroundStyle(Palette.tabActive) }
        }
        .padding(16)
        .foregroundStyle(Palette.text)
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("Quy tắc riêng")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Lưu") {
                    saving = true
                    Task {
                        await browser.blocker.setOwn(text)
                        browser.refreshRules()
                        note = browser.blocker.ownError ?? "Đã lưu. Tải lại trang để thấy."
                        saving = false
                    }
                }
                .disabled(saving)
            }
        }
        .onAppear { text = browser.blocker.ownText }
    }
}
