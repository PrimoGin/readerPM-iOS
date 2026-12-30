import SwiftUI
import WebKit

struct SettingsView: View {
    @Environment(PikPakModel.self) private var pikpak
    @Environment(DownloadManager.self) private var downloads
    @Environment(BrowserModel.self) private var browser

    @AppStorage(Appearance.key) private var look = 0
    @AppStorage("player.autonext") private var goesOn = true
    @AppStorage(Options.buffer) private var buffer = 0
    @AppStorage(Options.connections) private var connections = 6
    @AppStorage(Options.parallel) private var parallel = 2
    @AppStorage(Options.asksWeb) private var asksWeb = true
    @AppStorage(Options.duck) private var duck = false
    @AppStorage(Options.shrinks) private var shrinks = true
    @AppStorage(Options.looksUp) private var looksUp = true
    @AppStorage(Options.translatesMovies) private var translatesMovies = true
    @AppStorage(Options.javBus) private var javBus = ""

    @State private var asksHost = false
    @State private var host = ""
    @State private var hostIsWrong = false

    private var movies: MovieLibrary { .shared }

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        VersionCard()
                        accounts
                        appearance.id("nen")
                        watching
                        downloading
                        web.id("web")
                        movieInfo.id("phim")
                        privacy
                        tools
                        application.id("app")
                    }
                    .foregroundStyle(Palette.text)
                    .padding(16)
                }
                #if DEBUG
                .task {
                    // Bài thử chụp phần dưới của trang: `-cuon web`.
                    guard let place = UserDefaults.standard.string(forKey: "cuon") else { return }
                    try? await Task.sleep(for: .seconds(1))
                    reader.scrollTo(place, anchor: .top)
                }
                #endif
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("Cài đặt")
            .toolbarBackground(Palette.background, for: .navigationBar)
        }
        .alert("Tên miền JavBus", isPresented: $asksHost) {
            TextField(Options.javBusReady, text: $host)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Lưu") { saveHost() }
            Button("Dùng tên miền gốc") { javBus = "" }
            Button("Huỷ", role: .cancel) {}
        } message: {
            Text("Khi trang đổi địa chỉ hoặc bị chặn thì gõ tên miền mới vào đây.")
        }
        .alert("Chưa đúng tên miền", isPresented: $hostIsWrong) {
            Button("Đóng", role: .cancel) {}
        } message: {
            Text("Tên miền có dạng www.javbus.com. App vẫn dùng \(Options.javBusHost).")
        }
    }

    // MARK: - Các nhóm

    private var accounts: some View {
        SettingsGroup("Tài khoản") {
            SettingLink(icon: "cloud", title: "PikPak",
                        note: !pikpak.isLoggedIn ? "Chưa đăng nhập. Vào tab Thư viện để đăng nhập"
                            : pikpak.remembersPassword ? "Đã đăng nhập, có ghi nhớ mật khẩu" : "Đã đăng nhập, không ghi nhớ mật khẩu") { PikPakAccount() }
            SettingsLine()
            SettingLink(icon: "paperplane", title: "Telegram",
                        note: TelegramModel.shared.stage == .ready ? "Đã đăng nhập. Proxy, file xem tạm" : "Tài khoản, proxy, file xem tạm") { TelegramSettings() }
            SettingsLine()
            NasList(opens: false)
            SettingsLine()
            SettingLink(icon: "key.horizontal", title: "File đăng nhập", note: "Chuyển đăng nhập sang máy khác bằng file .pkcred") { LoginFileScreen() }
        }
    }

    private var appearance: some View {
        SettingsGroup("Giao diện") {
            SettingChoice(icon: "circle.lefthalf.filled", title: "Nền của app",
                          explanation: "Trình phát và màn xem ảnh luôn nền đen.",
                          options: [.init(value: Appearance.dark.rawValue, name: "Tối"), .init(value: Appearance.cream.rawValue, name: "Kem", note: "Nền kem, chữ màu mực như icon"),
                                    .init(value: Appearance.system.rawValue, name: "Theo iPhone", note: "Máy để Sáng thì nền kem, để Tối thì nền tối")],
                          choice: $look)
        }
    }

    private var watching: some View {
        SettingsGroup("Xem phim") {
            SettingToggle(icon: "forward.end", title: "Hết phim tự sang tập kế",
                          note: "Đếm ngược \(PlayerModel.countdown) giây, bấm Huỷ thì đứng lại", isOn: $goesOn)
            SettingsLine()
            SettingChoice(icon: "gauge.with.dots.needle.33percent", title: "Bộ đệm khi xem",
                          explanation: "Chỉ cho phim phát bằng VLC. Đang xem thì mở lại phim mới đổi.",
                          options: [
                            .init(value: 0, name: "Vừa, 3 giây", note: "Mở phim và tua nhanh nhất"),
                            .init(value: 1, name: "Lớn, 20 giây", note: "Mạng lúc nhanh lúc chậm. Mở và tua có thể chờ lâu hơn"),
                            .init(value: 2, name: "Rất lớn, 60 giây", note: "Mạng hay đứt vài giây. Tốn bộ nhớ hơn"),
                          ], choice: $buffer)
            SettingsLine()
            SettingLink(icon: "captions.bubble", title: "Phụ đề", note: ModelNews.waiting.isEmpty ? "Dịch sang tiếng Việt, phụ đề AI, mô hình nghe" : "Mô hình nghe có bản mới: " + ModelNews.waiting) { SubtitleSettings() }
        }
    }

    private var downloading: some View {
        SettingsGroup("Tải về", note: "Phim tải về nằm ở app Tệp → Trên iPhone → readerPM.") {
            SettingChoice(icon: "square.split.1x2", title: "Số luồng mỗi file", note: connections == 1 ? "1 luồng" : "\(connections) luồng cùng tải một file",
                          explanation: "Nhiều luồng thường tải nhanh hơn, nhưng có máy chủ chặn khi mở quá nhiều. Áp dụng cho file tải từ lúc này.",
                          options: Options.connectionChoices.map { .init(value: $0, name: "\($0) luồng", note: $0 == 6 ? "Mức có sẵn của app" : nil) },
                          choice: $connections)
            SettingsLine()
            SettingChoice(icon: "square.stack.3d.down.right", title: "Tải cùng lúc", note: "\(parallel) file, còn lại xếp hàng",
                          options: Options.parallelChoices.map { .init(value: $0, name: "\($0) file", note: $0 == 2 ? "Mức có sẵn của app" : nil) },
                          choice: $parallel)
            SettingsLine()
            SettingToggle(icon: "questionmark.folder", title: "Hỏi khi trang web đưa file",
                          note: asksWeb ? "Hiện lời hỏi, anh bấm mới tải" : "Trang đưa file là tải luôn", isOn: $asksWeb)
            SettingsLine()
            YtDlpRow()
            SettingsLine()
            SettingLink(icon: "internaldrive", title: "Dung lượng", note: "Kho PikPak, NAS, iPhone và phần dọn được") { StorageScreen() }
        }
        .onChange(of: parallel) { downloads.limitChanged() }
    }

    private var web: some View {
        SettingsGroup("Duyệt web") {
            SettingChoice(icon: "magnifyingglass", title: "Tìm kiếm bằng",
                          explanation: "Dùng cho thanh địa chỉ và các gợi ý khi đang gõ.",
                          options: [.init(value: false, name: "Google"), .init(value: true, name: "DuckDuckGo", note: "Không theo dõi người tìm")],
                          choice: $duck)
            SettingsLine()
            SettingLink(icon: "shield.lefthalf.filled", title: "Chặn quảng cáo", note: browser.blocker.summary) { BlockerScreen(browser: browser, tab: nil) }
            SettingsLine()
            SettingToggle(icon: "macwindow.badge.plus", title: "Chặn cửa sổ bật lên", note: "Giữ lại cả những lần trang tự chuyển sang trang lạ",
                          isOn: Binding(get: { browser.guardsJumps }, set: { browser.guardsJumps = $0 }))
            SettingsLine()
            SettingToggle(icon: "rectangle.compress.vertical", title: "Thu thanh địa chỉ khi cuộn", note: "Cuộn lên hoặc chạm vào thanh nhỏ là hiện lại", isOn: $shrinks)
            SettingsLine()
            SettingLink(icon: "network", title: "Mạng và DNS", note: NetChoice.shared.summary) { NetworkSettings() }
            SettingsLine()
            SettingLabel(icon: "safari", title: "Bộ hiển thị trang", note: "WebKit \(Self.webKit), đi theo bản iOS")
        }
    }

    private var movieInfo: some View {
        SettingsGroup("Thông tin phim", note: looksUp ? "App gửi mã phim, không gửi tên file, tới r18.dev và JavBus. Đổi cách dịch hay tên miền thì phim tra từ lúc này mới theo." : nil) {
            SettingToggle(icon: "info.circle", title: "Tra thông tin phim", note: "Theo mã trong tên file; bấm ⋯ ở phim để xem", isOn: $looksUp)
            if looksUp {
                SettingsLine()
                SettingToggle(icon: "photo.on.rectangle", title: "Ảnh bìa trong danh sách", note: "Tra ngay khi mở thư mục",
                              isOn: Binding(get: { movies.showsInLists }, set: { movies.showsInLists = $0 }))
                SettingsLine()
                SettingToggle(icon: "character.book.closed", title: "Dịch sang tiếng Việt", note: "Tên phim, thể loại, nội dung, bằng Google Dịch", isOn: $translatesMovies)
                SettingsLine()
                SettingButton(icon: "link", title: "Tên miền JavBus", note: Options.host(javBus) ?? Options.javBusReady) {
                    host = javBus
                    asksHost = true
                }
                SettingsLine()
                SettingLink(icon: "questionmark.square.dashed", title: "Phim không tìm thấy",
                            note: movies.missing.isEmpty ? "Chưa có phim nào" : "\(movies.missing.count) mã không nguồn nào có") { MissingMovies() }
            }
        }
    }

    private var privacy: some View {
        SettingsGroup("Riêng tư") {
            SettingToggle(icon: "eye.slash", title: "Chế độ kín đáo", note: "Làm mờ tên phim và ảnh bìa, che màn hình khi chuyển app",
                          isOn: Binding(get: { Privacy.shared.isOn }, set: { Privacy.shared.isOn = $0 }))
            SettingsLine()
            SettingToggle(icon: "clock.badge.xmark", title: "Giấu phim xem dở", note: "Không hiện thẻ xem tiếp ở Thư viện; app vẫn nhớ chỗ đang xem",
                          isOn: Binding(get: { Privacy.shared.hidesRecent }, set: { Privacy.shared.hidesRecent = $0 }))
        }
    }

    private var tools: some View {
        SettingsGroup("Công cụ") {
            SettingLink(icon: "speedometer", title: "Đo tốc độ", note: "Mạng, PikPak và phim vừa xem") { SpeedScreen() }
        }
    }

    private var application: some View {
        SettingsGroup("Ứng dụng") {
            SettingLink(icon: "heart.text.square", title: "Giới thiệu", note: "Thư viện, mô hình và giấy phép") { AboutScreen() }
            SettingsLine()
            SettingLink(icon: "ladybug", title: "Log lỗi gần nhất", note: "Có chữ khi app từng tự tắt; chép ra để gửi đi") { CrashLogScreen() }
        }
    }

    // MARK: - Việc nhỏ

    private static let webKit = Bundle(for: WKWebView.self).object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"

    private func saveHost() {
        if host.trimmingCharacters(in: .whitespaces).isEmpty {
            javBus = ""
        } else if let good = Options.host(host) {
            javBus = good
        } else {
            // Hộp thoại cũ phải đóng xong mới mở được hộp khác.
            Task {
                try? await Task.sleep(for: .milliseconds(400))
                hostIsWrong = true
            }
        }
    }
}

/// Tài khoản PikPak: ghi nhớ mật khẩu, đăng xuất.
struct PikPakAccount: View {
    @Environment(PikPakModel.self) private var pikpak
    @State private var confirmsLogout = false
    @State private var asksPassword = false
    @State private var password = ""
    @State private var checking = false
    @State private var error: String?

    var body: some View {
        SettingsPage(title: "PikPak") {
            if pikpak.isLoggedIn {
                SettingsGroup(note: error) {
                    SettingLabel(icon: "person.crop.circle", title: pikpak.username, note: "Đã đăng nhập")
                    SettingsLine()
                    SettingToggle(icon: "key", title: "Ghi nhớ mật khẩu", note: checking ? "Đang đăng nhập thử…" : "Hết phiên thì app tự đăng nhập lại", isOn: rememberBinding)
                        .disabled(checking)
                    SettingsLine()
                    SettingButton(icon: "rectangle.portrait.and.arrow.right", title: "Đăng xuất", color: Palette.tabActive) { confirmsLogout = true }
                }
            } else {
                Text("Chưa đăng nhập. Anh vào tab Thư viện → PikPak.").foregroundStyle(Palette.textMuted)
            }
        }
        .asksFirst("Đăng xuất PikPak?", isPresented: $confirmsLogout, titleVisibility: .visible) {
            Button("Đăng xuất", role: .destructive) { Task { await pikpak.logout() } }
            Button("Huỷ", role: .cancel) {}
        } message: {
            Text("App sẽ xoá phiên và mật khẩu đã nhớ trên iPhone này.")
        }
        .alert("Nhập lại mật khẩu PikPak", isPresented: $asksPassword) {
            SecureField("Mật khẩu", text: $password)
            Button("Ghi nhớ") { rememberPassword() }
            Button("Huỷ", role: .cancel) { password = "" }
        } message: {
            Text("App đăng nhập thử một lần cho chắc rồi mới nhớ.")
        }
    }

    /// Tắt thì xoá mật khẩu ngay; bật lại thì phải nhập vì app không còn giữ.
    private var rememberBinding: Binding<Bool> {
        Binding(
            get: { pikpak.remembersPassword },
            set: { on in
                error = nil
                if on { asksPassword = true } else { Task { await pikpak.forgetPassword() } }
            }
        )
    }

    private func rememberPassword() {
        let typed = password
        password = ""
        guard !typed.isEmpty else { return }
        checking = true
        Task {
            do {
                try await pikpak.login(username: pikpak.username, password: typed, remember: true)
            } catch {
                self.error = errorText(error)
            }
            checking = false
        }
    }
}

/// Các mã tra không ra: tra lại từng mã hoặc bỏ khỏi danh sách.
struct MissingMovies: View {
    @State private var working: String?
    @State private var note: String?

    private var movies: MovieLibrary { .shared }

    var body: some View {
        let codes = movies.missing.sorted { $0.value.at > $1.value.at }
        List {
            Section {
                ForEach(codes, id: \.key) { code, item in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(code)
                            if !item.film.isEmpty { Text(item.film).font(.footnote).foregroundStyle(Palette.textMuted).lineLimit(2).truncationMode(.middle) }
                            Text("Tra lần cuối " + item.at.formatted(.dateTime.day().month().hour().minute())).font(.footnote).foregroundStyle(Palette.textMuted)
                        }
                        .secret()
                        Spacer()
                        if working == code { ProgressView() } else {
                            Button("Tra lại") { again(code, item.film) }.buttonStyle(.bordered).disabled(working != nil)
                        }
                    }
                    .swipeActions { Button("Bỏ", role: .destructive) { movies.forgetMissing(code) } }
                }
            } footer: {
                Text(note ?? (codes.isEmpty ? "Phim nào tra không ra thì hiện ở đây." : "Mỗi mã tự tra lại sau một ngày, khi anh mở tới phim đó. Vuốt sang trái để bỏ một mã."))
            }
            .listRowBackground(Palette.surface)
            .listRowSeparatorTint(Palette.border)
        }
        .tint(Palette.tabActive)
        .foregroundStyle(Palette.text)
        .scrollContentBackground(.hidden)
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("Phim không tìm thấy")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func again(_ code: String, _ film: String) {
        working = code
        note = nil
        Task {
            do {
                note = try await movies.load(code, film: film, again: true) == nil ? "\(code): vẫn chưa có." : "\(code): đã tìm thấy."
            } catch { note = errorText(error).map { "\(code): " + $0 } }
            working = nil
        }
    }
}
