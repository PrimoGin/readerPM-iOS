import SwiftUI

/// Màn đăng nhập, nằm ngay trong tab PikPak của Thư viện (minh hoạ số 6).
struct PikPakLoginForm: View {
    @Environment(PikPakModel.self) private var pikpak

    @State private var username = ""
    @State private var password = ""
    @State private var remember = true
    @State private var showsPassword = false
    @State private var busy = false
    @State private var error: String?
    @FocusState private var focus: Field?

    private enum Field { case username, password }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Đăng nhập PikPak").font(.title2.bold())
                Text(pikpak.notice ?? "Dùng tài khoản PikPak của anh để xem phim trong kho.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.textMuted)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Email hoặc số điện thoại").font(.footnote.weight(.semibold))
                TextField("", text: $username, prompt: Text(verbatim: "ten@email.com").foregroundStyle(Palette.textMuted))
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .submitLabel(.next)
                    .focused($focus, equals: .username)
                    .onSubmit { focus = .password }
                    .modifier(FieldBox())
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Mật khẩu").font(.footnote.weight(.semibold))
                HStack(spacing: 0) {
                    Group {
                        if showsPassword {
                            TextField("", text: $password, prompt: passwordPrompt)
                        } else {
                            SecureField("", text: $password, prompt: passwordPrompt)
                        }
                    }
                    .textContentType(.password)
                    .submitLabel(.go)
                    .focused($focus, equals: .password)
                    .onSubmit(submit)

                    Button {
                        showsPassword.toggle()
                    } label: {
                        Image(systemName: showsPassword ? "eye.slash" : "eye")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.textMuted)
                    .accessibilityLabel(showsPassword ? "Ẩn mật khẩu" : "Hiện mật khẩu")
                }
                .modifier(FieldBox(trailing: 4))
            }

            Toggle(isOn: $remember) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Ghi nhớ mật khẩu")
                    Text("Hết phiên thì app tự đăng nhập lại")
                        .font(.footnote)
                        .foregroundStyle(Palette.textMuted)
                }
            }
            .tint(Palette.accentButton)

            if let error {
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(Palette.tabActive)
            }

            Button(action: submit) {
                Group {
                    if busy {
                        ProgressView().tint(.white)
                    } else {
                        Text("Đăng nhập").font(.body.weight(.semibold))
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Palette.accentButton, in: RoundedRectangle(cornerRadius: 14))
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .disabled(busy)

            Text("Mật khẩu chỉ lưu trong Keychain của iPhone này.")
                .font(.footnote)
                .foregroundStyle(Palette.textMuted)
                .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Palette.text)
        .padding(.horizontal, 20)
        .padding(.top, 30)
        .onAppear {
            if username.isEmpty { username = pikpak.username }
        }
    }

    private var passwordPrompt: Text {
        Text("Mật khẩu PikPak").foregroundStyle(Palette.textMuted)
    }

    private func submit() {
        let name = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !busy else { return }
        guard !name.isEmpty, !password.isEmpty else {
            error = "Anh nhập đủ tài khoản và mật khẩu nhé."
            return
        }
        focus = nil
        error = nil
        busy = true
        Task {
            do {
                try await pikpak.login(username: name, password: password, remember: remember)
                password = ""
            } catch {
                self.error = errorText(error)
            }
            busy = false
        }
    }
}

struct FieldBox: ViewModifier {
    var trailing: CGFloat = 16
    var capitalization = TextInputAutocapitalization.never

    func body(content: Content) -> some View {
        content
            .textInputAutocapitalization(capitalization)
            .autocorrectionDisabled()
            .padding(.leading, 16)
            .padding(.trailing, trailing)
            .frame(minHeight: 52)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.fieldBorder))
    }
}
