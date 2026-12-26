import SwiftUI

/// Cài đặt mạng cho màn hình đọc và sửa. SwiftUI dựng sẵn trang con từ lúc trang mẹ hiện, nên trang con mà tự giữ bản
/// chép riêng thì lần mở sau hiện lại lựa chọn cũ (Sơn quay video 26/12: chọn Cloudflare, mở lại thấy AdGuard).
@MainActor
@Observable
final class NetChoice {
    static let shared = NetChoice()

    var setting = WebTunnel.shared.setting {
        didSet {
            guard setting != oldValue else { return }
            WebTunnel.shared.change(setting)
            Task { await WebTunnel.shared.apply() }
        }
    }

    var summary: String {
        (SecureDNS.named(setting.dns)?.name ?? "DNS của máy") + (setting.cuts ? " · tách gói" : "") + (setting.rescues ? " · tự vượt chặn" : "")
    }

    private init() {}
}

/// Cài đặt → Duyệt web → Mạng và DNS, như trang cùng tên của readerPM.
struct NetworkSettings: View {
    @Bindable private var choice = NetChoice.shared
    @State private var checking = false
    @State private var result: String?
    @State private var logs = true
    @State private var detours = 0

    private var setting: WebTunnel.Setting { choice.setting }

    var body: some View {
        Form {
            Group {
            Section {
                Toggle("Tách gói để qua chặn tên trang", isOn: $choice.setting.cuts)
                if setting.cuts {
                    Picker("Cách tách gói", selection: $choice.setting.cut) {
                        ForEach(ClientHello.Cut.allCases) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                }
            } footer: {
                Text("Nhà mạng chặn vài trang bằng cách đọc tên trang trong gói đầu tiên. App gửi gói đó thành nhiều mảnh để bộ lọc không đọc được.")
            }
            Section {
                Picker("DNS cho trình duyệt", selection: $choice.setting.dns) {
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
                    TextField("ID cấu hình NextDNS", text: $choice.setting.nextId)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                if !setting.dns.isEmpty && !setting.rescues { Toggle("Dùng DNS này cho mọi trang", isOn: $choice.setting.everywhere) }
                Toggle("Tự vượt chặn của nhà mạng", isOn: $choice.setting.rescues)
                if detours > 0 {
                    HStack {
                        Text("\(detours) trang đang đi vòng")
                        Spacer()
                        Button("Quên hết") {
                            WebTunnel.shared.routes.clear()
                            WebTunnel.shared.refresh()
                            detours = 0
                        }
                        .foregroundStyle(Palette.tabActive)
                    }
                }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                if !setting.dns.isEmpty && !setting.everywhere && !setting.rescues {
                    Text("Tắt “cho mọi trang”: app hỏi DNS của máy trước, trang nào nối không được mới hỏi DNS đã chọn.")
                }
                Text("Tự vượt chặn: trang nào cũng đi thẳng trước như Safari, không vào được mới dùng DNS riêng và tách gói. App nhớ cách vào được cho lần sau, riêng cho Wi-Fi và 4G. Muốn mọi trang đều qua DNS riêng và tách gói thì tắt mục này; trang nào hỏng thì app vẫn cho đi thẳng. Các mục này chỉ dùng cho trình duyệt và phim tải từ web; PikPak và NAS vẫn nối thẳng.")
                }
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
                Text("Đổi xong thì tải lại trang đang mở. Trang vẫn như cũ thì tắt hẳn app rồi mở lại, vì trình duyệt còn giữ kết nối cũ.")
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
            result = nil
            detours = 0
        }
        .onAppear {
            logs = NetLog.isOn
            detours = WebTunnel.shared.routes.count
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
    static let size = 100_000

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
