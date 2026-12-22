import SwiftUI

struct RootView: View {
    @State private var pikpak: PikPakModel
    @State private var nas: NasModel
    @State private var catalog: Catalog
    @State private var translators: Translators
    @State private var playback: Playback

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
    }

    var body: some View {
        TabView {
            LibraryView()
                .tabChrome("Thư viện", icon: "books.vertical")
            ComingSoonView(title: "Trình duyệt", note: "Trình duyệt bắt link sẽ có ở giai đoạn 2.")
                .tabChrome("Trình duyệt", icon: "globe")
            ComingSoonView(title: "Tải về", note: "Danh sách tải về sẽ có ở giai đoạn 2.")
                .tabChrome("Tải về", icon: "arrow.down.to.line")
            SettingsView()
                .tabChrome("Cài đặt", icon: "slider.horizontal.3")
        }
        .tint(Palette.tabActive)
        .environment(pikpak)
        .environment(nas)
        .environment(catalog)
        .environment(translators)
        .environment(playback)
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

/// Màn giữ chỗ cho các tab chưa làm.
struct ComingSoonView: View {
    let title: String
    let note: String

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.background.ignoresSafeArea()
                ContentUnavailableView(title, systemImage: "hammer", description: Text(note))
                    .foregroundStyle(Palette.textMuted)
            }
            .navigationTitle(title)
            .toolbarBackground(Palette.background, for: .navigationBar)
        }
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
