import Foundation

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
    private func url(_ profile: String) -> URL? {
        let clean = profile.trimmingCharacters(in: .whitespaces)
        return URL(string: id == "nextdns" ? address + (clean.isEmpty ? "dns-query" : NasPath.escape(clean)) : address)
    }

    /// Địa chỉ số của chính các máy chủ DNS, khỏi phải hỏi DNS của nhà mạng.
    static let fixed: [String: [String]] = Dictionary(uniqueKeysWithValues: all.compactMap { dns in
        URL(string: dns.address)?.host.map { ($0, dns.servers) }
    })

    struct Answer: Sendable {
        /// Trống là không có trang này, hoặc DNS cố ý chặn.
        let addresses: [String]
        let seconds: Double
    }

    /// Hỏi địa chỉ của một trang (RFC 8484). Ném lỗi khi không tới được máy chủ DNS.
    func lookup(_ host: String, profile: String, session: URLSession) async throws -> Answer {
        let four = try await ask(host, type: 1, profile, session)
        return four.addresses.isEmpty && !four.blocked ? (try await ask(host, type: 28, profile, session)).answer : four.answer
    }

    private struct Reply {
        var addresses: [String] = []
        var blocked = false
        var seconds = 300.0
        var answer: Answer { Answer(addresses: addresses, seconds: min(max(seconds, 30), 3600)) }
    }

    private func ask(_ host: String, type: UInt8, _ profile: String, _ session: URLSession) async throws -> Reply {
        guard let url = url(profile), let question = Self.question(host, type) else { throw URLError(.badURL) }
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.httpMethod = "POST"
        request.setValue("application/dns-message", forHTTPHeaderField: "Content-Type")
        request.setValue("application/dns-message", forHTTPHeaderField: "Accept")
        request.httpBody = Data(question)
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, let reply = Self.read([UInt8](data), type) else {
            throw URLError(.badServerResponse)
        }
        return reply
    }

    private static func question(_ host: String, _ type: UInt8) -> [UInt8]? {
        var out: [UInt8] = [0, 0, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0]
        for label in host.split(separator: ".") {
            let bytes = Array(label.utf8)
            guard bytes.count < 64 else { return nil }
            out.append(UInt8(bytes.count))
            out += bytes
        }
        return out + [0, 0, type, 0, 1]
    }

    private static func read(_ d: [UInt8], _ type: UInt8) -> Reply? {
        func u16(_ i: Int) -> Int { Int(d[i]) << 8 | Int(d[i + 1]) }
        func skipName(_ start: Int) -> Int? {
            var i = start
            while i < d.count {
                if d[i] == 0 { return i + 1 }
                if d[i] >= 0xC0 { return i + 2 }
                i += 1 + Int(d[i])
            }
            return nil
        }
        guard d.count >= 12, d[2] & 0x80 != 0 else { return nil }
        let code = d[3] & 15
        guard code == 0 || code == 3 else { return nil } // 3: không có tên này; mã khác là máy chủ trục trặc
        var at = 12
        for _ in 0..<u16(4) {
            guard let next = skipName(at) else { return nil }
            at = next + 4
        }
        var out = Reply()
        for _ in 0..<u16(6) {
            guard let i = skipName(at), i + 10 <= d.count else { break }
            let kind = u16(i), life = u16(i + 4) << 16 | u16(i + 6), size = u16(i + 8)
            let body = i + 10
            guard body + size <= d.count else { break }
            if kind == Int(type) && (size == 4 || size == 16) {
                let raw = Array(d[body..<(body + size)])
                if raw.allSatisfy({ $0 == 0 }) {
                    out.blocked = true // 0.0.0.0: DNS cố ý chặn
                } else {
                    out.addresses.append(size == 4 ? raw.map { "\($0)" }.joined(separator: ".")
                        : stride(from: 0, to: 16, by: 2).map { String(Int(raw[$0]) << 8 | Int(raw[$0 + 1]), radix: 16) }.joined(separator: ":"))
                    out.seconds = min(out.seconds, Double(life))
                }
            }
            at = body + size
        }
        return out
    }
}
