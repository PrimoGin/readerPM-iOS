import SwiftUI

struct SettingsView: View {
    @Environment(PikPakModel.self) private var pikpak
    @Environment(Translators.self) private var translators
    @State private var editingKey: Translators.Engine?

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
                    section("Nguồn khác") { later("Telegram") }
                    section("Dịch phụ đề") {
                        key(.groq)
                        line
                        key(.gemini)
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

    private var networkNote: String {
        let s = WebTunnel.shared.setting
        return (SecureDNS.named(s.dns)?.name ?? "DNS của máy") + (s.cuts ? " · tách gói" : "")
    }

    private func later(_ name: String) -> some View { row(name, note: "Sắp có") }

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
