import CommonCrypto
import CryptoKit
import SwiftUI
import UniformTypeIdentifiers

/// File đăng nhập `.pkcred`, dùng chung với bản Android: PikPak, khoá API của Telegram, danh sách NAS, khoá bằng mật khẩu
/// anh đặt (AES-256-GCM, khoá suy ra bằng PBKDF2-SHA256 120.000 vòng). Khoá Gemini và Groq không nằm trong file.
enum LoginFile {
    private static let mark = "PKCRED1"

    struct WrongPassword: LocalizedError { var errorDescription: String? { "Sai mật khẩu của file." } }

    private static func key(_ password: String, _ salt: Data) throws -> SymmetricKey {
        var out = [UInt8](repeating: 0, count: 32)
        let typed = Array(password.utf8CString.dropLast())
        let status = salt.withUnsafeBytes { bytes in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), typed, typed.count, bytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                                 CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 120_000, &out, out.count)
        }
        guard status == kCCSuccess else { throw NasError("Không tạo được khoá từ mật khẩu.") }
        return SymmetricKey(data: out)
    }

    static func lock(_ body: JSONMap, _ password: String) throws -> Data {
        let salt = Data((0..<16).map { _ in UInt8.random(in: 0...255) }), nonce = AES.GCM.Nonce()
        let box = try AES.GCM.seal(try JSONSerialization.data(withJSONObject: body), using: try key(password, salt), nonce: nonce)
        return Data((mark + "\n" + (salt + Data(nonce) + box.ciphertext + box.tag).base64EncodedString() + "\n").utf8)
    }

    static func isLocked(_ file: Data) -> Bool { String(decoding: file.prefix(16), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix(mark) }

    static func read(_ file: Data, _ password: String) throws -> JSONMap {
        let text = String(decoding: file, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\u{FEFF}", with: "")
        var body = Data(text.utf8)
        if text.hasPrefix(mark) {
            guard let all = Data(base64Encoded: String(text.dropFirst(mark.count)), options: .ignoreUnknownCharacters), all.count > 44 else { throw NasError("File đăng nhập bị hỏng.") }
            let box = try AES.GCM.SealedBox(nonce: try AES.GCM.Nonce(data: all[16..<28]), ciphertext: all[28..<(all.count - 16)], tag: all.suffix(16))
            do { body = try AES.GCM.open(box, using: try key(password, all.prefix(16))) } catch is CryptoKitError { throw WrongPassword() }
        }
        guard let map = try JSONSerialization.jsonObject(with: body) as? JSONMap else { throw NasError("File này không phải file đăng nhập.") }
        return map
    }

    // MARK: - Gom và áp dụng

    @MainActor
    static func collect(_ pikpak: PikPakModel, _ nas: NasModel) -> JSONMap {
        var out: JSONMap = ["app": "readerPM iOS", "created": Int(Date().timeIntervalSince1970 * 1000)]
        if pikpak.isLoggedIn {
            var part: JSONMap = ["username": pikpak.username]
            if let password = PikPakSession.savedPassword { part["password"] = password }
            out["pikpak"] = part
        }
        if let keys = TelegramModel.savedKeys { out["telegram"] = ["api_id": keys.id, "api_hash": keys.hash] }
        if !nas.servers.isEmpty {
            out["nas"] = nas.servers.map { s -> JSONMap in
                ["id": s.id, "name": s.name, "type": s.kind.rawValue.lowercased(), "lan": s.lan, "ts": s.tailscale, "port": s.port, "path": s.path,
                 "user": s.user, "pass": s.password, "https": s.https, "qb": s.hasQBittorrent, "qbPort": s.qbPort ?? 8080, "qbUser": s.qbUser ?? "", "qbPass": s.qbPassword ?? ""]
            }
        }
        return out
    }

    /// Trong file có gì, mỗi thứ một dòng.
    static func summary(_ body: JSONMap) -> [String] {
        var out: [String] = []
        if let p = body.object("pikpak") { out.append("PikPak: \(p.text("username"))" + (p.text("password").isEmpty ? " (không kèm mật khẩu)" : "")) }
        if body.object("telegram") != nil { out.append("Khoá API của Telegram") }
        let servers = body.list("nas")
        if !servers.isEmpty { out.append("NAS: " + servers.map { $0.text("name") }.joined(separator: ", ")) }
        return out
    }

    /// Trả về từng dòng đã làm được gì.
    @MainActor
    static func apply(_ body: JSONMap, _ pikpak: PikPakModel, _ nas: NasModel) async -> [String] {
        var out: [String] = []
        var added = 0
        for one in body.list("nas") {
            guard let kind = NasServer.Kind.allCases.first(where: { $0.rawValue.lowercased() == one.text("type").lowercased() }) else { continue }
            var s = NasServer()
            s.name = one.text("name").isEmpty ? (one.text("lan").isEmpty ? one.text("ts") : one.text("lan")) : one.text("name")
            s.kind = kind
            if let same = nas.servers.first(where: { $0.id == one.text("id") || ($0.name == s.name && $0.kind == kind) }) { s.id = same.id } else if !one.text("id").isEmpty { s.id = one.text("id") }
            (s.lan, s.tailscale, s.port, s.path) = (one.text("lan"), one.text("ts"), Int(one.number("port")), one.text("path"))
            (s.user, s.password, s.https) = (one.text("user"), one.text("pass"), one.flag("https"))
            if one.flag("qb") { (s.qbPort, s.qbUser, s.qbPassword) = (Int(one.number("qbPort")), one.text("qbUser"), one.text("qbPass")) }
            do {
                try nas.save(s)
                added += 1
            } catch { out.append("NAS \(s.name): \(errorText(error) ?? "chưa lưu được")") }
        }
        if added > 0 { out.append("Đã lưu \(added) NAS.") }
        if let t = body.object("telegram") {
            if TelegramModel.savedKeys != nil { out.append("Telegram đã có khoá API trên máy này nên giữ nguyên.") } else {
                do {
                    try TelegramModel.shared.setKeys(id: t.text("api_id"), hash: t.text("api_hash"))
                    out.append("Đã lưu khoá API Telegram. Anh vào Telegram để đăng nhập bằng số điện thoại.")
                } catch { out.append("Telegram: \(errorText(error) ?? "chưa lưu được")") }
            }
        }
        if let p = body.object("pikpak") {
            if pikpak.isLoggedIn { out.append("PikPak đang đăng nhập nên giữ nguyên.") } else if p.text("password").isEmpty {
                out.append("PikPak: file không kèm mật khẩu, anh đăng nhập ở tab Thư viện.")
            } else {
                do {
                    try await pikpak.login(username: p.text("username"), password: p.text("password"), remember: true)
                    out.append("Đã đăng nhập PikPak.")
                } catch { out.append("PikPak: \(errorText(error) ?? "chưa đăng nhập được")") }
            }
        }
        return out.isEmpty ? ["File không có gì để nhập."] : out
    }
}

struct LoginDocument: FileDocument {
    static let readableContentTypes = [UTType.data]
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

/// Cài đặt → Tài khoản → File đăng nhập.
struct LoginFileScreen: View {
    @Environment(PikPakModel.self) private var pikpak
    @Environment(NasModel.self) private var nas
    @State private var password = ""
    @State private var repeated = ""
    @State private var asksExport = false
    @State private var document: LoginDocument?
    @State private var picks = false
    @State private var picked: Data?
    @State private var asksPassword = false
    @State private var opened: JSONMap?
    @State private var busy = false
    @State private var notes: [String] = []

    var body: some View {
        SettingsPage(title: "File đăng nhập") {
            SettingsGroup(note: "Để chuyển đăng nhập giữa iPhone và máy Android. File có mật khẩu PikPak (nếu app đang nhớ), khoá API Telegram và NAS; không có khoá Gemini, Groq. Ai có file và mật khẩu của file là vào được, nên anh cất kỹ, dùng xong thì xoá.") {
                SettingButton(icon: "square.and.arrow.up", title: "Xuất ra file", note: "Đặt mật khẩu rồi lưu file .pkcred") { asksExport = true }
                SettingsLine()
                SettingButton(icon: "square.and.arrow.down", title: "Nhập từ file", note: "File .pkcred của bản Android hoặc iPhone", isBusy: busy) { picks = true }
            }
            if let opened {
                SettingsGroup("Trong file có") {
                    ForEach(LoginFile.summary(opened), id: \.self) { SettingLabel(icon: "checkmark", title: $0) }
                    SettingsLine()
                    SettingButton(icon: "tray.and.arrow.down", title: "Nhập hết vào iPhone này", color: Palette.tabActive, isBusy: busy) {
                        busy = true
                        Task {
                            notes = await LoginFile.apply(opened, pikpak, nas)
                            self.opened = nil
                            busy = false
                        }
                    }
                }
            }
            ForEach(notes, id: \.self) { Text($0).font(.subheadline) }
        }
        .alert("Mật khẩu cho file", isPresented: $asksExport) {
            SecureField("Mật khẩu, từ 6 ký tự", text: $password)
            SecureField("Gõ lại lần nữa", text: $repeated)
            Button("Xuất") { export() }
            Button("Huỷ", role: .cancel) { forget() }
        } message: { Text("Quên mật khẩu này thì không mở lại file được.") }
        .alert("Mật khẩu của file", isPresented: $asksPassword) {
            SecureField("Mật khẩu", text: $password)
            Button("Mở") { open() }
            Button("Huỷ", role: .cancel) { forget() }
        }
        .fileExporter(isPresented: Binding(get: { document != nil }, set: { if !$0 { document = nil } }), document: document, contentType: .data,
                      defaultFilename: "readerPM.pkcred") { result in
            switch result {
            case .success: notes = ["Đã lưu file đăng nhập."]
            case let .failure(error): notes = [error.localizedDescription]
            }
        }
        .fileImporter(isPresented: $picks, allowedContentTypes: [.item]) { result in
            guard case let .success(file) = result else { return }
            let scoped = file.startAccessingSecurityScopedResource()
            defer { if scoped { file.stopAccessingSecurityScopedResource() } }
            guard let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size < 2_000_000, let data = try? Data(contentsOf: file) else {
                return notes = ["Không đọc được file này."]
            }
            notes = []
            picked = data
            if LoginFile.isLocked(data) {
                Task {
                    try? await Task.sleep(for: .milliseconds(500)) // chờ khung chọn file đóng xong
                    asksPassword = true
                }
            } else { open() }
        }
    }

    private func forget() { (password, repeated) = ("", "") }

    private func export() {
        defer { forget() }
        guard password.count >= 6, password == repeated else { return notes = [password == repeated ? "Mật khẩu cần từ 6 ký tự." : "Hai lần gõ mật khẩu không giống nhau."] }
        do { document = LoginDocument(data: try LoginFile.lock(LoginFile.collect(pikpak, nas), password)) } catch { notes = [errorText(error) ?? "Chưa tạo được file."] }
    }

    private func open() {
        defer { forget() }
        guard let picked else { return }
        do { opened = try LoginFile.read(picked, password) } catch { notes = [errorText(error) ?? "Chưa mở được file."] }
    }
}
