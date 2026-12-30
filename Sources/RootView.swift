import SwiftUI

struct RootView: View {
    @State private var pikpak: PikPakModel
    @State private var nas: NasModel
    @State private var catalog: Catalog
    @State private var translators: Translators
    @State private var playback: Playback
    @State private var downloads: DownloadManager
    @State private var browser: BrowserModel
    @Environment(\.scenePhase) private var scenePhase
    /// Bài thử tự động mở thẳng một tab bằng `-tab 2`.
    @State private var tab = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)["tab"].flatMap { Int("\($0)") } ?? 0

    @State private var message: String?

    init() {
        let pikpak = PikPakModel()
        _pikpak = State(initialValue: pikpak)
        let nas = NasModel()
        let catalog = Catalog(pikpak: pikpak, nas: nas)
        _nas = State(initialValue: nas)
        _catalog = State(initialValue: catalog)
        let translators = Translators()
        _translators = State(initialValue: translators)
        _playback = State(initialValue: Playback(catalog: catalog, translators: translators))
        _downloads = State(initialValue: DownloadManager(catalog: catalog))
        _browser = State(initialValue: BrowserModel())
    }

    var body: some View {
        TabView(selection: $tab) {
            LibraryView()
                .tabChrome(0).tag(0)
            BrowserView()
                .tabChrome(1).tag(1)
            DownloadsView()
                .tabChrome(2).tag(2)
            SettingsView()
                .tabChrome(3).tag(3)
        }
        .tint(Palette.tabActive)
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active {
                LocalFiles.keepVisible()
                Task { await WebTunnel.shared.apply() }
                downloads.appBecameActive()
            }
            if scenePhase == .background {
                downloads.appLeft()
                if playback.isSmall {
                    if playback.current?.isFloating == false { playback.current?.pause() }
                    playback.current?.cancelNext()
                }
                WebTunnel.shared.left()
            }
            if scenePhase != .inactive { PickedEar.inBackground(scenePhase == .background) }
        }
        .task { if let text = PickedEar.recover() { message = text } }
        .task { if let text = await ModelNews.check() { Toasts.shared.show(text) } }
        .overlay { BottomLayer(tab: $tab) }
        .overlay { if playback.isSmall, let film = playback.current { MiniPlayer(model: film).id(ObjectIdentifier(film)).environment(\.colorScheme, .dark) } }
        .overlay { if Privacy.shared.isOn && scenePhase != .active { PrivacyCover() } }
        .onChange(of: downloads.pageToOpen) { if downloads.pageToOpen != nil { tab = 1 } }
        .onChange(of: pikpak.shareToOpen) { if pikpak.shareToOpen != nil { tab = 0 } }
        .onOpenURL { open($0) }
        #if DEBUG
        .task {
            guard CommandLine.arguments.contains("--player"), let name = CommandLine.arguments.last else { return }
            playback.play(PlayItem(source: .local, fileId: name, folderId: "", name: name), folder: [])
            try? await Task.sleep(for: .seconds(2))
            playback.current?.hearFilm(.foreign)
        }
        .task {
            // Mở phim có hai phụ đề rồi bật so sánh; thêm `--panel` thì mở cả bảng Phụ đề.
            guard CommandLine.arguments.contains("--so-sanh") else { return }
            let film = PlayItem(source: .local, fileId: "chuong.mkv", folderId: "", name: "chuong.mkv")
            for (name, text) in [("SubtitleCat 889 · Tiếng Nhật", "今日はとても天気がいいですね、散歩に行きましょう。"), ("SubtitleCat 912 · Tiếng Việt", "Hôm nay trời đẹp quá, mình đi dạo nhé!")] {
                _ = try? SavedSubtitles.save(Data("1\n00:00:00,000 --> 00:02:00,000\n\(text)\n".utf8), name: "ZZZQ-001 · " + name, for: film)
            }
            playback.play(film, folder: [])
            try? await Task.sleep(for: .seconds(2))
            playback.current?.subtitles.toggleCompare()
        }
        .task {
            // Mở phim, thu nhỏ rồi (tham số thứ hai là "to-lai") mở to lại.
            guard CommandLine.arguments.contains("--nho") else { return }
            playback.play(PlayItem(source: .local, fileId: "chuong.mkv", folderId: "", name: "chuong.mkv"), folder: [])
            try? await Task.sleep(for: .seconds(6))
            playback.shrink()
            guard CommandLine.arguments.contains("to-lai") else { return }
            try? await Task.sleep(for: .seconds(14))
            playback.expand()
        }
        .task {
            // Tới lúc hết tập 1 của thư mục "thu" do bài thử để lại.
            guard CommandLine.arguments.contains("--next"), let list = try? await catalog.list(.local(path: "thu")), let first = list.first(where: \.isVideo) else { return }
            playback.play(first.playItem, folder: list)
            try? await Task.sleep(for: .seconds(5))
            playback.current?.seek(to: 28_000)
        }
        .sheet(isPresented: .constant(CommandLine.arguments.contains("--screen"))) {
            NavigationStack {
                switch CommandLine.arguments.last {
                case "storage": StorageScreen()
                case "mang": NetworkSettings()
                case "nhat-ky": NetLogScreen()
                case "phu-de": SubtitleSettings()
                case "dich": TranslateSettings()
                case "chan": BlockerScreen(browser: browser, tab: nil)
                case "gioi-thieu": AboutScreen()
                case "tai-khoan": PikPakAccount()
                case "khong-co": MissingMovies()
                case "loi": CrashLogScreen()
                case "kieu-chu": SubtitleLookScreen()
                case "thu-muc-phu-de": SubtitleFolderScreen()
                case "dang-nhap": LoginFileScreen()
                case "speed": SpeedScreen()
                case "speech": SpeechScreen()
                case "chat": TelegramChatScreen(sample: TelegramTalk(sample: SelfTestData.chat))
                case "store": TelegramStore()
                case "share": FolderScreen(sample: SelfTestData.shared, share: "VOabc123")
                case "shares": ShareListScreen()
                case "chu", "ten": SubtitleTryout(names: CommandLine.arguments.last == "ten", model: SubtitleModel(catalog: catalog, translators: Translators()))
                default: TorrentScreen(server: SelfTestData.ftp)
                }
            }
        }
        #endif
        .alert("readerPM", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("Đóng", role: .cancel) {}
        } message: { Text(message ?? "") }
        .onChange(of: TSConverter.shared.message) {
            guard let text = TSConverter.shared.message else { return }
            message = text
            TSConverter.shared.message = nil
        }
        // Đang mở phim hoặc tấm "Thêm link" thì tấm xác minh phải hiện từ đó, không hiện được từ màn nằm dưới.
        .captchaSheet(pikpak, active: (playback.current == nil || playback.isSmall) && !pikpak.captchaInSheet)
        .fullScreenCover(item: Binding(get: { playback.isSmall ? nil : playback.current }, set: { _ in })) { player in
            PlayerView(model: player)
                .captchaSheet(pikpak, active: true)
                .preferredColorScheme(.dark)
        }
        // Phải đứng cuối cùng: trình phát, khung thu nhỏ và mọi bảng mở ra ở trên mới nhận được. Màn nào thiếu một thứ là văng app.
        .environment(pikpak)
        .environment(nas)
        .environment(catalog)
        .environment(translators)
        .environment(playback)
        .environment(downloads)
        .environment(browser)
    }

    /// Mở phim từ app Tệp hoặc nút Chia sẻ: phát thẳng file gốc, không chép.
    private func open(_ url: URL) {
        guard url.isFileURL else { return }
        if !AppSignature.opensInPlace, !url.resolvingSymlinksInPath().path.hasPrefix(LocalFiles.root.resolvingSymlinksInPath().path + "/") {
            // Không nhớ chỗ file gốc được (xem `AppSignature`): chép vào thư mục readerPM rồi phát. Phim nặng nên chép ngoài luồng chính.
            let copy = LocalFiles.freeSpot(url.lastPathComponent)
            Task {
                do {
                    try await Task.detached {
                        let scoped = url.startAccessingSecurityScopedResource()
                        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                        try FileManager.default.copyItem(at: url, to: copy)
                    }.value
                    playback.play(LocalFiles.item(copy))
                } catch { message = errorText(error) }
            }
            return
        }
        do {
            let item: PlayItem
            if let link = try LinkedFiles.shared.add(url) {
                item = LinkedFiles.shared.item(for: link)
            } else {
                item = LocalFiles.item(url)
            }
            playback.play(item)
        } catch { message = errorText(error) }
    }
}

private let tabNames = [("Thư viện", "books.vertical"), ("Trình duyệt", "globe"), ("Tải về", "arrow.down.to.line"), ("Cài đặt", "slider.horizontal.3")]

private extension View {
    /// Thanh thật của iOS để trong suốt, `GlassBar` vẽ đè lên.
    func tabChrome(_ i: Int) -> some View {
        toolbarBackground(Liquid.isReal ? .automatic : .hidden, for: .tabBar).tabItem { Label(tabNames[i].0, systemImage: tabNames[i].1) }
    }
}

/// Thanh dưới kính mờ và thẻ báo, nằm trên mọi tab.
private struct BottomLayer: View {
    @Binding var tab: Int
    @Environment(\.verticalSizeClass) private var height

    var body: some View {
        GeometryReader { room in
            let home = room.safeAreaInsets.bottom, low = height == .compact
            let drop: CGFloat = home > 0 ? (low ? 14 : 22) : -4
            ZStack(alignment: .bottom) {
                if !Liquid.isReal {
                    GlassBar(titles: tabNames.map { (name: $0.0, icon: $0.1) }, picked: tab) { i in
                        if i == tab { TabRoot.back() } else { tab = i }
                    }
                    .offset(y: drop)
                }
                ToastStack().padding(.bottom, (low ? 32 : 49) + 10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .ignoresSafeArea(.keyboard)
    }
}

/// Bấm lại tab đang mở thì về màn đầu của tab, như thanh của iOS.
@MainActor
private enum TabRoot {
    static func back() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let root = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController, let tabs = find(UITabBarController.self, in: root),
              let shown = tabs.selectedViewController, let stack = find(UINavigationController.self, in: shown), stack.viewControllers.count > 1 else { return }
        stack.popToRootViewController(animated: true)
    }

    private static func find<T: UIViewController>(_ type: T.Type, in root: UIViewController) -> T? {
        if let it = root as? T { return it }
        for child in root.children { if let it = find(type, in: child) { return it } }
        return nil
    }
}

extension View {
    /// Tấm xác minh chỉ đóng qua finishCaptcha, nên bỏ qua lệnh gán từ SwiftUI.
    func captchaSheet(_ pikpak: PikPakModel, active: Bool) -> some View {
        sheet(item: Binding(get: { active ? pikpak.captcha : nil }, set: { _ in })) { request in
            CaptchaSheet(request: request) { pikpak.finishCaptcha($0) }
        }
    }
}
