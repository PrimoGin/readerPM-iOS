import SwiftUI

/// Cài đặt → Duyệt web → Mạng và DNS, như trang cùng tên của readerPM.
struct NetworkSettings: View {
    @State private var setting = WebTunnel.shared.setting
    @State private var checking = false
    @State private var result: String?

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
                Text("Tự vượt chặn: trang nào nối không được thì app hỏi lại địa chỉ ở DNS khác. Các mục này chỉ dùng cho trình duyệt và phim tải từ web; PikPak và NAS vẫn nối thẳng.")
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
