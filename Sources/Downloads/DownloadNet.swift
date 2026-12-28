import Foundation
import WebKit

/// Lỗi của máy chủ, không phải do mạng chập chờn: thử lại cũng vậy.
struct DownloadRefused: LocalizedError {
    let text: String
    /// Mã trả lời, khi lỗi do máy chủ từ chối.
    let status: Int?

    init(_ text: String, status: Int? = nil) {
        self.text = text
        self.status = status
    }

    var errorDescription: String? { text }
    /// Link hết hạn hoặc file không còn: xin link mới thì may ra được.
    var isGone: Bool { [401, 403, 404, 410].contains(status) }
}

enum DownloadNet {
    /// PikPak, NAS và máy trong nhà nối thẳng; phim trên web đi qua đường của trình duyệt (DNS riêng, tách gói).
    static func session(for url: URL, _ headers: [String: String]) -> URLSession {
        let host = (url.host ?? "").lowercased()
        let straight = headers["Authorization"] != nil || host.hasSuffix("mypikpak.com") || host.hasSuffix("mypikpak.net")
            || WebTunnel.isLocal(host)
        // Cổng trong máy đã chịu thua máy chủ này: phiên có proxy thì iOS không dùng HTTP/3, nên phải là phiên trần.
        return straight || WebTunnel.shared.routes.path(host) == .direct ? direct : WebTunnel.shared.session()
    }

    private static let direct = URLSession(configuration: configuration())

    static func configuration() -> URLSessionConfiguration {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 40
        c.httpMaximumConnectionsPerHost = 8
        c.httpShouldSetCookies = false
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return c
    }

    static func request(_ url: URL, _ headers: [String: String], range: ClosedRange<Int64>? = nil) async -> URLRequest {
        var r = URLRequest(url: url)
        for (name, value) in headers { r.setValue(value, forHTTPHeaderField: name) }
        // Cookie theo đúng máy chủ của từng link, không đem cookie trang này gửi sang máy khác.
        if headers["Cookie"] == nil, headers["Authorization"] == nil, let cookie = await WebCookies.header(for: url) {
            r.setValue(cookie, forHTTPHeaderField: "Cookie")
        }
        // Bản nén thì số byte không khớp với khúc đã hỏi.
        if range != nil { r.setValue("identity", forHTTPHeaderField: "Accept-Encoding") }
        if let host = url.host, WebTunnel.shared.routes.path(host) == .direct { r.assumesHTTP3Capable = true }
        if let range { r.setValue("bytes=\(range.lowerBound)-\(range.upperBound)", forHTTPHeaderField: "Range") }
        return r
    }

    /// Kilobyte đầu của một link, để biết nó thật ra là gì.
    struct Head: Sendable {
        let response: URLResponse
        let status: Int
        let bytes: Data
        /// Có giá trị khi máy chủ cho tải từng khúc.
        let size: Int64?

        /// Danh sách HLS dù địa chỉ hay kiểu file ghi khác đi.
        var isHLS: Bool {
            (response.mimeType ?? "").lowercased().contains("mpegurl")
                || String(decoding: bytes.prefix(64), as: UTF8.self).contains("#EXTM3U")
        }

        /// Trang web, thông báo lỗi hoặc ảnh, không phải phim.
        var isNotFilm: Bool {
            let start = [UInt8](bytes.prefix(4))
            let isPicture = start.starts(with: [0x89, 0x50, 0x4E, 0x47]) || start.starts(with: [0xFF, 0xD8, 0xFF])
                || start.starts(with: [0x47, 0x49, 0x46, 0x38])
            return isPicture || start.first == UInt8(ascii: "<") || start.first == UInt8(ascii: "{")
        }
    }

    static func head(_ url: URL, _ headers: [String: String]) async throws -> Head {
        // Đọc theo dòng chảy rồi ngắt, để lỡ máy chủ trả cả file cũng không nuốt hết bộ nhớ.
        let (stream, response) = try await session(for: url, headers).bytes(for: request(url, headers, range: 0...1023))
        defer { stream.task.cancel() }
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        var bytes = Data()
        if (200..<300).contains(http.statusCode) {
            for try await byte in stream {
                bytes.append(byte)
                if bytes.count >= 1024 { break }
            }
        }
        let size = http.statusCode == 206
            ? http.value(forHTTPHeaderField: "Content-Range")?.split(separator: "/").last.flatMap { Int64($0) } : nil
        return Head(response: response, status: http.statusCode, bytes: bytes, size: size)
    }

    /// Tải trọn một mẩu; mạng chập chờn thì thử lại vài lần, mỗi lần chờ lâu hơn.
    /// `again`: bị từ chối thì hỏi lại thêm mấy lần, vì có máy chủ trả 404 chỉ do đang bận hoặc bị hỏi dồn dập.
    static func piece(_ url: URL, _ headers: [String: String], range: ClosedRange<Int64>? = nil, again: Int = 0) async throws -> Data {
        var last: Error = URLError(.unknown)
        var headers = headers
        var again = again
        for attempt in 0..<5 {
            try Task.checkCancellation()
            if attempt > 0 { try await Task.sleep(for: .seconds(Double(attempt) * 1.5)) }
            do {
                let (data, response) = try await session(for: url, headers).data(for: request(url, headers, range: range))
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                if let range {
                    // Máy chủ trả cả file thay vì một khúc: không được ghi vào giữa file.
                    guard status == 206 else { throw refusal(status) }
                    guard Int64(data.count) == range.upperBound - range.lowerBound + 1 else { throw URLError(.networkConnectionLost) }
                } else if !(200..<300).contains(status) {
                    throw refusal(status)
                }
                return data
            } catch let error as DownloadRefused {
                last = error
                // Kho ảnh hay từ chối yêu cầu có ghi tên trang khác: thử lại một lần không ghi.
                if error.status == 403, headers["Referer"] != nil || headers["Origin"] != nil {
                    headers["Referer"] = nil
                    headers["Origin"] = nil
                    continue
                }
                // 403, 404, 410 thường là link hết hạn; các mã khác có khi chỉ do máy chủ bận.
                if [403, 404, 410].contains(error.status) {
                    if again == 0 { throw error }
                    again -= 1
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                last = error
            }
        }
        throw last
    }

    static func refusal(_ status: Int) -> DownloadRefused {
        switch status {
        case 401, 403, 410: return DownloadRefused("Máy chủ không cho tải (\(status)). Link có thể đã hết hạn.", status: status)
        case 404: return DownloadRefused("Máy chủ báo không có file ở link này (404). Link đã hết hạn, hoặc chỉ mở được ngay trong trang.", status: status)
        default: return DownloadRefused("Máy chủ trả lỗi \(status).", status: status)
        }
    }
}

/// Cookie của trình duyệt trong app, cho máy chủ chỉ nhận người đã mở trang.
@MainActor
enum WebCookies {
    private static var recent: [String: (header: String?, date: Date)] = [:]

    /// Vừa mở lại trang: cookie có thể đã đổi.
    static func forget() { recent = [:] }

    static func header(for url: URL) async -> String? {
        guard let host = url.host?.lowercased() else { return nil }
        // Phim HLS có hàng nghìn mẩu cùng một máy chủ: nhớ nửa phút, khỏi hỏi lại từng mẩu.
        let key = (url.scheme ?? "") + "|" + host
        if let had = recent[key], Date().timeIntervalSince(had.date) < 30 { return had.header }
        var all = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        // Phim bắt trong thẻ riêng tư thì cookie nằm ở kho riêng.
        if let hidden = PrivateStore.current { all = await hidden.httpCookieStore.allCookies() + all }
        let fits = all.filter { cookie in
            let domain = cookie.domain.lowercased()
            let fitsHost = domain.hasPrefix(".") ? ("." + host).hasSuffix(domain) : host == domain
            return fitsHost && (!cookie.isSecure || url.scheme == "https")
        }
        let header = fits.isEmpty ? nil : fits.map { $0.name + "=" + $0.value }.joined(separator: "; ")
        recent[key] = (header, Date())
        return header
    }
}
