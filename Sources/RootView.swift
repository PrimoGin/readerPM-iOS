import SwiftUI

struct RootView: View {
    @State private var pikpak: PikPakModel
    @State private var nas: NasModel
    @State private var catalog: Catalog
    @State private var translators: Translators
    @State private var playback: Playback
    @State private var downloads: DownloadManager
    @Environment(\.scenePhase) private var scenePhase
    /// Bài thử tự động mở thẳng một tab bằng `-tab 2`.
    @State private var tab = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)["tab"].flatMap { Int("\($0)") } ?? 0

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
    }

    var body: some View {
        TabView(selection: $tab) {
            LibraryView()
                .tabChrome("Thư viện", icon: "books.vertical").tag(0)
            BrowserView()
                .tabChrome("Trình duyệt", icon: "globe").tag(1)
            DownloadsView()
                .tabChrome("Tải về", icon: "arrow.down.to.line").tag(2)
            SettingsView()
                .tabChrome("Cài đặt", icon: "slider.horizontal.3").tag(3)
        }
        .tint(Palette.tabActive)
        .environment(pikpak)
        .environment(nas)
        .environment(catalog)
        .environment(translators)
        .environment(playback)
        .environment(downloads)
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active {
                Task { await WebTunnel.shared.apply() }
                downloads.appBecameActive()
            }
            if scenePhase == .background { downloads.appLeft() }
        }
        // Đang mở phim hoặc tấm "Thêm link" thì tấm xác minh phải hiện từ đó, không hiện được từ màn nằm dưới.
        .captchaSheet(pikpak, active: playback.current == nil && !pikpak.captchaInSheet)
        .fullScreenCover(item: Binding(get: { playback.current }, set: { _ in })) { player in
            PlayerView(model: player)
                .captchaSheet(pikpak, active: true)
        }
    }
}

private extension View {
    /// Nền thanh dưới phải đặt trên từng tab, đặt trên TabView thì không ăn.
    func tabChrome(_ title: String, icon: String) -> some View {
        self
            .toolbarBackground(Palette.tabBar, for: .tabBar)
            .toolbarBackground(.visible, for: .tabBar)
            .tabItem { Label(title, systemImage: icon) }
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
