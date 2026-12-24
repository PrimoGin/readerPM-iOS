import SwiftUI

struct SettingsView: View {
    @Environment(PikPakModel.self) private var pikpak
    @Environment(Translators.self) private var translators
    @State private var editingKey: Translators.Engine?
    @AppStorage("ai.wait") private var waits = true
    @AppStorage("player.autonext") private var goesOn = true

    @State private var confirmsLogout = false
    @State private var asksPassword = false
    @State private var password = ""
    @State private var checking = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    section("PikPak") { account }
                    section("NAS") { NasList(opens: false) }
                    section("Telegram") { link("Tài khoản, proxy, dung lượng") { TelegramSettings() } }
                    section("Dịch phụ đề") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Dịch bằng")
                            Picker("Dịch bằng", selection: Binding(get: { translators.preferred }, set: { translators.preferred = $0 })) {
                                ForEach(Translators.Engine.allCases) { Text($0.rawValue).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            Text("Bộ đang chọn hết lượt trong ngày hoặc hỏng khoá thì app tự dùng bộ kia.").font(.footnote).foregroundStyle(Palette.textMuted)
                        }
                        .padding(.vertical, 12)
                        line
                        key(.gemini)
                        line
                        key(.groq)
                    }
                    section("Xem phim") {
                        Toggle(isOn: $goesOn) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Hết phim tự sang tập kế")
                                Text("Đếm ngược \(PlayerModel.countdown) giây, bấm Huỷ thì đứng lại").font(.footnote).foregroundStyle(Palette.textMuted)
                            }
                        }
                        .tint(Palette.accentButton)
                        .padding(.vertical, 12)
                    }
                    section("Phụ đề AI") {
                        link("Mô hình nghe") { SpeechScreen() }
                        line
                        Toggle(isOn: $waits) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Chờ phụ đề khi mở và tua")
                                Text("Phim đứng lại tới khi có sẵn khoảng một phút chữ").font(.footnote).foregroundStyle(Palette.textMuted)
                            }
                        }
                        .tint(Palette.accentButton)
                        .padding(.vertical, 12)
                    }
                    section("Duyệt web") {
                        NavigationLink { NetworkSettings() } label: {
                            HStack {
                                row("Mạng và DNS", note: networkNote)
                                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.textMuted)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        line
                        YtDlpRow()
                    }
                    section("Riêng tư") {
                        Toggle(isOn: Binding(get: { Privacy.shared.isOn }, set: { Privacy.shared.isOn = $0 })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Chế độ kín đáo")
                                Text("Làm mờ tên phim và ảnh bìa, che màn hình khi chuyển app").font(.footnote).foregroundStyle(Palette.textMuted)
                            }
                        }
                        .tint(Palette.accentButton)
                        .padding(.vertical, 12)
                    }
                    section("Thông tin phim") {
                        Toggle(isOn: Binding(get: { MovieLibrary.shared.showsInLists }, set: { MovieLibrary.shared.showsInLists = $0 })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Hiện ảnh bìa trong danh sách")
                                Text("Tra theo mã trong tên file ở r18.dev và JavBus, dịch bằng Google").font(.footnote).foregroundStyle(Palette.textMuted)
                            }
                        }
                        .tint(Palette.accentButton)
                        .padding(.vertical, 12)
                    }
                    section("Công cụ") {
                        link("Dung lượng") { StorageScreen() }
                        line
                        link("Đo tốc độ") { SpeedScreen() }
                    }
                    Text("readerPM bản \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?")")
                        .font(.footnote)
                        .foregroundStyle(Palette.textMuted)
                        .frame(maxWidth: .infinity)
                }
                .foregroundStyle(Palette.text)
                .padding(16)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("Cài đặt")
            .toolbarBackground(Palette.background, for: .navigationBar)
        }
        .sheet(item: $editingKey) { KeyForm(engine: $0) }
        .confirmationDialog("Đăng xuất PikPak?", isPresented: $confirmsLogout, titleVisibility: .visible) {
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

    @ViewBuilder private var account: some View {
        if pikpak.isLoggedIn {
            VStack(alignment: .leading, spacing: 3) {
                Text(pikpak.username)
                Text("Đã đăng nhập").font(.footnote).foregroundStyle(Palette.textMuted)
            }
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            line
            Toggle("Ghi nhớ mật khẩu", isOn: rememberBinding)
                .tint(Palette.accentButton)
                .disabled(checking)
                .frame(minHeight: 56)
            if let error {
                Text(error).font(.footnote).foregroundStyle(Palette.tabActive).padding(.bottom, 10)
            }
            line
            Button { confirmsLogout = true } label: {
                Text("Đăng xuất")
                    .foregroundStyle(Palette.tabActive)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            row("Chưa đăng nhập", note: "Vào tab Thư viện")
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

    private var line: some View { Divider().overlay(Palette.border) }

    private func key(_ engine: Translators.Engine) -> some View {
        Button { editingKey = engine } label: {
            row("Khoá " + engine.rawValue, note: translators.hints[engine] ?? "Chưa nhập")
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func link<Screen: View>(_ name: String, @ViewBuilder to screen: @escaping () -> Screen) -> some View {
        NavigationLink(destination: screen) {
            HStack {
                Text(name)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.textMuted)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var networkNote: String {
        let s = WebTunnel.shared.setting
        return (SecureDNS.named(s.dns)?.name ?? "DNS của máy") + (s.cuts ? " · tách gói" : "")
    }

    private func row(_ name: String, note: String) -> some View {
        HStack {
            Text(name)
            Spacer()
            Text(note).font(.subheadline).foregroundStyle(Palette.textMuted)
        }
        .frame(minHeight: 56)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.textMuted)
                .padding(.horizontal, 4)
            VStack(alignment: .leading, spacing: 0, content: content)
                .padding(.horizontal, 16)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
        }
    }
}
