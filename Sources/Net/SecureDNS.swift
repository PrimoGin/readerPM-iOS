import Foundation
import Network

/// Các DNS qua HTTPS chọn được cho trình duyệt, cùng danh sách với readerPM.
struct SecureDNS: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let note: String
    private let address: String
    private let servers: [String]

    static let all = [
        SecureDNS(id: "adguard", name: "AdGuard", note: "Chặn quảng cáo và theo dõi",
                  address: "https://dns.adguard-dns.com/dns-query", servers: ["94.140.14.14", "94.140.15.15"]),
        SecureDNS(id: "adguard-plain", name: "AdGuard không lọc", note: "Không chặn gì",
                  address: "https://unfiltered.adguard-dns.com/dns-query", servers: ["94.140.14.140", "94.140.14.141"]),
        SecureDNS(id: "cloudflare", name: "Cloudflare 1.1.1.1", note: "Nhanh, không chặn gì",
                  address: "https://cloudflare-dns.com/dns-query", servers: ["1.1.1.1", "1.0.0.1"]),
        SecureDNS(id: "cloudflare-security", name: "Cloudflare 1.1.1.2", note: "Chặn trang độc hại",
                  address: "https://security.cloudflare-dns.com/dns-query", servers: ["1.1.1.2", "1.0.0.2"]),
        SecureDNS(id: "google", name: "Google 8.8.8.8", note: "Ổn định, không chặn gì",
                  address: "https://dns.google/dns-query", servers: ["8.8.8.8", "8.8.4.4"]),
        SecureDNS(id: "quad9", name: "Quad9 9.9.9.9", note: "Chặn trang độc hại và lừa đảo",
                  address: "https://dns.quad9.net/dns-query", servers: ["9.9.9.9", "149.112.112.112"]),
        SecureDNS(id: "mullvad", name: "Mullvad", note: "Không chặn gì",
                  address: "https://dns.mullvad.net/dns-query", servers: ["194.242.2.2"]),
        SecureDNS(id: "mullvad-adblock", name: "Mullvad chặn quảng cáo", note: "Chặn quảng cáo và theo dõi",
                  address: "https://adblock.dns.mullvad.net/dns-query", servers: ["194.242.2.3"]),
        SecureDNS(id: "nextdns", name: "NextDNS", note: "Danh sách chặn tự chọn trên my.nextdns.io",
                  address: "https://dns.nextdns.io/", servers: ["45.90.28.0", "45.90.30.0"]),
    ]

    static func named(_ id: String) -> SecureDNS? { all.first { $0.id == id } }

    /// `profile` là ID cấu hình NextDNS, các DNS khác bỏ qua.
    func context(profile: String) -> NWParameters.PrivacyContext? {
        let clean = profile.trimmingCharacters(in: .whitespaces)
        let full = id == "nextdns" ? address + (clean.isEmpty ? "dns-query" : NasPath.escape(clean)) : address
        guard let url = URL(string: full) else { return nil }
        let context = NWParameters.PrivacyContext(description: "readerpm.dns." + id)
        context.requireEncryptedNameResolution(
            true, fallbackResolver: .https(url, serverAddresses: servers.map { .hostPort(host: .init($0), port: 443) }))
        return context
    }
}
