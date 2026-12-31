import SwiftUI

/// Các NAS đã thêm. Ở Thư viện bấm để mở; ở Cài đặt bấm để sửa.
struct NasList: View {
    let opens: Bool

    @Environment(NasModel.self) private var nas
    @State private var editing: NasServer?

    var body: some View {
        VStack(spacing: 0) {
            ForEach(nas.servers) { server in
                HStack(spacing: 0) {
                    if opens {
                        NavigationLink(value: FolderPlace(folder: .nas(server: server.id, path: ""), name: server.name)) {
                            row(server)
                        }
                        Button { editing = server } label: {
                            Image(systemName: "slider.horizontal.3")
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .foregroundStyle(Palette.textMuted)
                        .accessibilityLabel("Sửa \(server.name)")
                    } else {
                        Button { editing = server } label: { row(server) }
                    }
                }
                Divider().overlay(Palette.border)
            }
            Button { editing = NasServer() } label: {
                HStack(spacing: 14) {
                    Image(systemName: "plus").font(.system(size: 20)).frame(width: 28)
                    Text("Thêm NAS")
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Palette.tabActive)
                .frame(minHeight: 56)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.text)
        .sheet(item: $editing) { NasForm(server: $0, isNew: !nas.servers.contains($0)) }
    }

    private func row(_ server: NasServer) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "externaldrive.connected.to.line.below")
                .font(.system(size: 20))
                .foregroundStyle(Palette.accent2)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(server.name).lineLimit(1)
                Text([server.kind.rawValue, nas.routes[server.id]].compactMap { $0 }.joined(separator: " · "))
                    .font(.footnote)
                    .foregroundStyle(Palette.textMuted)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 64)
        .contentShape(Rectangle())
    }
}

/// Thêm hoặc sửa một NAS, cùng các ô với readerPM kể cả qBittorrent.
struct NasForm: View {
    let isNew: Bool

    @Environment(NasModel.self) private var nas
    @Environment(\.dismiss) private var dismiss
    @State private var draft: NasServer
    @State private var portText: String
    @State private var qbPort: String
    @State private var qbNote: String?
    @State private var busy: String?
    @State private var error: String?
    @State private var found: [String]?
    @State private var confirmsDelete = false
    @State private var work: Task<Void, Never>?

    init(server: NasServer, isNew: Bool) {
        self.isNew = isNew
        _draft = State(initialValue: server)
        _portText = State(initialValue: server.port > 0 ? "\(server.port)" : "")
        _qbPort = State(initialValue: server.qbPort.map { "\($0)" } ?? "")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SlideTabs(items: NasServer.Kind.allCases, picked: $draft.kind) { $0.rawValue }

                    scanner

                    field("Tên hiển thị", $draft.name, "NAS phòng khách", caps: true)
                    field("Địa chỉ trong nhà", $draft.lan, "192.168.1.10", keyboard: .URL)
                    field("Địa chỉ Tailscale (dùng khi ở ngoài)", $draft.tailscale, "100.x.x.x hoặc tên máy",
                          keyboard: .URL)
                    field(pathLabel, $draft.path, draft.kind == .webdav ? "dav/Phim" : "Phim", caps: true)
                    if draft.kind == .smb {
                        Text("Đúng tên thư mục chia sẻ trong OMV. Có thể thêm thư mục con, ví dụ Phim/Phim lẻ.")
                            .font(.footnote)
                            .foregroundStyle(Palette.textMuted)
                    }
                    field("Tên đăng nhập (trống là khách)", $draft.user, "")
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Mật khẩu").font(.footnote.weight(.semibold))
                        SecureField("", text: $draft.password).modifier(FieldBox())
                    }
                    field("Cổng (trống là \(draftDefaultPort))", $portText, "", keyboard: .numberPad)
                    if draft.kind == .webdav {
                        Toggle("Dùng HTTPS", isOn: $draft.https).toggleStyle(LucianSwitch())
                    }

                    torrentFields

                    if let error {
                        Text(error).font(.subheadline).foregroundStyle(Palette.tabActive)
                    }
                    Button(action: testAndSave) {
                        HStack(spacing: 10) {
                            if busy != nil { ProgressView() }
                            Text(busy ?? "Kiểm tra và lưu").font(.body.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .accentPlate(in: RoundedRectangle(cornerRadius: 14))
                    }
                    .disabled(busy != nil)
                    if error != nil && busy == nil {
                        Button("Vẫn lưu") { if let server = checked() { save(server) } }
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    if !isNew {
                        Button("Xoá NAS này khỏi app") { confirmsDelete = true }
                            .foregroundStyle(Palette.tabActive)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.text)
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle(isNew ? "Thêm NAS" : "Sửa NAS")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Huỷ") { dismiss() } }
            }
        }
        .tint(Palette.tabActive)
        .onDisappear { work?.cancel() }
        .asksFirst("Xoá \(draft.name)?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Xoá", role: .destructive) {
                do {
                    try nas.remove(draft.id)
                    dismiss()
                } catch { self.error = error.localizedDescription }
            }
            Button("Huỷ", role: .cancel) {}
        } message: {
            Text("Chỉ xoá thông tin trong app, phim trên NAS giữ nguyên.")
        }
    }

    @ViewBuilder private var torrentFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("qBittorrent trên NAS").font(.headline)
            Text("Không bắt buộc. Điền vào thì gửi được magnet về NAS tải và xem tiến độ ngay trong app.")
                .font(.footnote)
                .foregroundStyle(Palette.textMuted)
            field("Cổng trang web qBittorrent (thường là 8080)", $qbPort, "", keyboard: .numberPad)
            if !qbPort.isEmpty {
                field("Tên đăng nhập qBittorrent", Binding(get: { draft.qbUser ?? "" }, set: { draft.qbUser = $0 }), "admin")
                VStack(alignment: .leading, spacing: 8) {
                    Text("Mật khẩu qBittorrent").font(.footnote.weight(.semibold))
                    SecureField("", text: Binding(get: { draft.qbPassword ?? "" }, set: { draft.qbPassword = $0 })).modifier(FieldBox())
                }
                Button("Thử qBittorrent") { testTorrent() }
                    .foregroundStyle(Palette.tabActive)
                    .frame(minHeight: 44)
                    .disabled(busy != nil)
                if let qbNote { Text(qbNote).font(.subheadline) }
            }
        }
        .padding(.top, 10)
    }

    private func testTorrent() {
        error = nil
        qbNote = nil
        guard let server = checked() else { return }
        busy = "Đang thử qBittorrent…"
        work = Task {
            do { qbNote = "Vào được qBittorrent " + (try await nas.testQBittorrent(server)) } catch { qbNote = errorText(error) }
            busy = nil
        }
    }

    @ViewBuilder private var scanner: some View {
        Button(action: scan) {
            Label("Tìm NAS trong wifi nhà", systemImage: "magnifyingglass")
                .foregroundStyle(Palette.tabActive)
                .frame(minHeight: 44)
        }
        .disabled(busy != nil)
        if let found {
            if found.isEmpty {
                Text("Không thấy máy nào mở cổng \(wantedPort). Nếu iPhone vừa hỏi quyền mạng cục bộ thì anh cho phép rồi tìm lại.")
                    .font(.footnote)
                    .foregroundStyle(Palette.textMuted)
            }
            ForEach(found, id: \.self) { address in
                Button {
                    draft.lan = address
                    self.found = nil
                } label: {
                    Text(address)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .padding(.horizontal, 16)
                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }
    }

    private var pathLabel: String {
        switch draft.kind {
        case .smb: return "Thư mục chia sẻ (share)"
        case .ftp: return "Thư mục bắt đầu (trống là gốc)"
        case .webdav: return "Đường dẫn WebDAV"
        }
    }

    private var draftDefaultPort: String { "\(draft.defaultPort)" }

    private var wantedPort: Int { Int(portText) ?? draft.defaultPort }

    private func field(_ label: String, _ text: Binding<String>, _ hint: String,
                       keyboard: UIKeyboardType = .default, caps: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.footnote.weight(.semibold))
            TextField("", text: text, prompt: Text(hint).foregroundStyle(Palette.textMuted))
                .keyboardType(keyboard)
                .modifier(FieldBox(capitalization: caps ? .sentences : .never))
        }
    }

    /// Thông tin đã dọn sạch, hoặc `nil` nếu còn thiếu.
    private func checked() -> NasServer? {
        var s = draft
        let home = Self.hostAndPort(s.lan), away = Self.hostAndPort(s.tailscale)
        s.lan = home.host
        s.tailscale = away.host
        s.name = s.name.trimmingCharacters(in: .whitespacesAndNewlines)
        s.path = NasPath.trim(s.path.trimmingCharacters(in: .whitespacesAndNewlines))
        s.user = s.user.trimmingCharacters(in: .whitespacesAndNewlines)
        s.port = Int(portText) ?? home.port ?? away.port ?? 0
        s.qbPort = Int(qbPort)
        s.qbUser = s.qbUser?.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.lan.isEmpty && s.tailscale.isEmpty {
            error = "Anh nhập địa chỉ trong nhà hoặc địa chỉ Tailscale nhé."
            return nil
        }
        if s.kind == .smb && s.path.isEmpty {
            error = "Anh nhập tên thư mục chia sẻ của NAS nhé."
            return nil
        }
        if s.name.isEmpty { s.name = "NAS " + (s.lan.isEmpty ? s.tailscale : s.lan) }
        return s
    }

    /// Bỏ "smb://", tên đăng nhập và mọi thứ sau tên máy nếu lỡ dán cả địa chỉ; cổng thì tách riêng.
    static func hostAndPort(_ text: String) -> (host: String, port: Int?) {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let scheme = t.range(of: "://") { t = String(t[scheme.upperBound...]) }
        t = t.split(separator: "/").first.map(String.init) ?? ""
        if let at = t.lastIndex(of: "@") { t = String(t[t.index(after: at)...]) }
        // Nhiều dấu hai chấm là địa chỉ IPv6, không phải cổng.
        let parts = t.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return (t, nil) }
        return (String(parts[0]), Int(parts[1]).flatMap { (1...65_535).contains($0) ? $0 : nil })
    }

    private func testAndSave() {
        error = nil
        guard let server = checked() else { return }
        busy = "Đang nối thử…"
        work = Task {
            do {
                _ = try await nas.test(server)
                busy = nil
                save(server)
            } catch {
                busy = nil
                self.error = errorText(error)
            }
        }
    }

    private func save(_ server: NasServer) {
        do {
            try nas.save(server)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }

    private func scan() {
        error = nil
        found = nil
        busy = "Đang tìm…"
        let port = wantedPort
        work = Task {
            do { found = try await NasScanner.scan(port: port) } catch { self.error = errorText(error) }
            busy = nil
        }
    }
}
