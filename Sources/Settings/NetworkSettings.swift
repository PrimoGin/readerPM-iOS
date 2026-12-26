import SwiftUI

/// Cài đặt → Duyệt web → Mạng và DNS, như trang cùng tên của readerPM.
struct NetworkSettings: View {
    @State private var setting = WebTunnel.shared.setting
    @State private var checking = false
    @State private var result: String?
    @State private var logs = NetLog.isOn

    var body: some View {
        Form {
            Group {
            Section {
                Toggle("Tách gói để qua chặn tên trang", isOn: $setting.cuts)
                if setting.cuts {
                    Picker("Cách tách gói", selection: $setting.cut) {
                        ForEach(ClientHello.Cut.allCases) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                }
            } footer: {
                Text("Nhà mạng chặn vài trang bằng cách đọc tên trang trong gói đầu tiên. App gửi gói đó thành nhiều mảnh để bộ lọc không đọc được.")
            }
            Section {
                Picker("DNS cho trình duyệt", selection: $setting.dns) {
                    Text("DNS của máy").tag("")
                    ForEach(SecureDNS.all) { dns in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(dns.name)
                            Text(dns.note).font(.footnote).foregroundStyle(Palette.textMuted)
                        }
                        .tag(dns.id)
                    }
                }
                .pickerStyle(.navigationLink)
                if setting.dns == "nextdns" {
                    TextField("ID cấu hình NextDNS", text: $setting.nextId)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Toggle("Tự vượt chặn của nhà mạng", isOn: $setting.rescues)
            } footer: {
                Text("Tự vượt chặn: trang nào nối không được hoặc bị cắt thì app tự hỏi DNS khác, tách gói kiểu khác, rồi nhớ cách vào được cho lần sau. Các mục này chỉ dùng cho trình duyệt và phim tải từ web; PikPak và NAS vẫn nối thẳng.")
            }
            Section {
                Button { check() } label: {
                    HStack {
                        Text("Thử đường đi")
                        Spacer()
                        if checking { ProgressView() }
                    }
                }
                .disabled(checking)
                if let result { Text(result).font(.subheadline).foregroundStyle(Palette.textMuted) }
            } footer: {
                Text("Đổi xong thì tải lại trang đang mở.")
            }
            Section {
                Toggle("Ghi nhật ký mạng", isOn: $logs)
                NavigationLink("Xem và sao chép nhật ký") { NetLogScreen() }
            } footer: {
                Text("Ghi máy chủ nào nối được, nối bao lâu, hỏng vì gì, để tìm lỗi khi trang vào thất thường. Nhật ký chỉ nằm trên máy, có tên các trang đã mở nhưng không có đường dẫn, mật khẩu hay nội dung. Xoá lịch sử duyệt web thì nhật ký cũng xoá.")
            }
            }
            .listRowBackground(Palette.surface)
            .listRowSeparatorTint(Palette.border)
        }
        .tint(Palette.accentButton)
        .foregroundStyle(Palette.text)
        .scrollContentBackground(.hidden)
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("Mạng và DNS")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: logs) { NetLog.isOn = logs }
        .onChange(of: setting) {
            WebTunnel.shared.change(setting)
            result = nil
            Task { await WebTunnel.shared.apply() }
        }
    }

    private func check() {
        checking = true
        result = nil
        Task {
            await WebTunnel.shared.apply()
            let start = Date()
            do {
                guard let url = URL(string: "https://www.cloudflare.com/cdn-cgi/trace") else { return }
                let (_, response) = try await WebTunnel.shared.session().data(for: URLRequest(url: url, timeoutInterval: 20))
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                let time = Int(Date().timeIntervalSince(start) * 1000)
                result = status == 200 ? "Nối được, \(time) mili giây. Đã có \(WebTunnel.shared.served) kết nối đi đường này." : "Máy chủ trả lỗi \(status)."
            } catch {
                result = errorText(error) ?? "Bị ngắt."
            }
            checking = false
        }
    }
}

/// Nhật ký mạng: dòng mới nhất ở dưới cùng.
struct NetLogScreen: View {
    @State private var lines: [String] = []
    @State private var isReady = false
    @State private var note: String?
    @State private var asksClear = false

    /// Phần chép ra để gửi; đủ cho khoảng một ngày dùng.
    private static let size = 100_000

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 5) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                        Text(line)
                            .font(.caption2.monospaced())
                            .foregroundStyle(line.contains("HỎNG") || line.contains("KHÔNG") ? Palette.tabActive : Palette.text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(i)
                    }
                }
                .padding(16)
            }
            .overlay {
                if isReady && lines.isEmpty {
                    Text("Chưa có dòng nào. Mở vài trang rồi quay lại đây.").foregroundStyle(Palette.textMuted).padding(30)
                }
            }
            .task {
                lines = await NetLog.shared.text(Self.size).split(whereSeparator: \.isNewline).map(String.init)
                isReady = true
                try? await Task.sleep(for: .milliseconds(100))
                reader.scrollTo(lines.count - 1, anchor: .bottom)
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 12) {
                Button(note ?? "Sao chép nhật ký") {
                    Task {
                        UIPasteboard.general.string = NetLog.heading + (await NetLog.shared.text(Self.size))
                        note = "Đã chép"
                        try? await Task.sleep(for: .seconds(2))
                        note = nil
                    }
                }
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(Palette.text)
                .background(Palette.accentButton, in: Capsule())
                ShareLink(item: NetLog.file) { Image(systemName: "square.and.arrow.up").frame(width: 48, height: 48) }
                    .accessibilityLabel("Gửi cả file nhật ký")
                Button { asksClear = true } label: { Image(systemName: "trash").frame(width: 48, height: 48) }
                    .accessibilityLabel("Xoá nhật ký")
            }
            .buttonStyle(.plain)
            .disabled(lines.isEmpty)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Palette.background)
        }
        .foregroundStyle(Palette.text)
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("Nhật ký mạng")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Xoá nhật ký mạng?", isPresented: $asksClear, titleVisibility: .visible) {
            Button("Xoá", role: .destructive) {
                NetLog.shared.clear()
                lines = []
            }
        }
    }
}
