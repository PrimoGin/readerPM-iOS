import Foundation

/// Liệt kê thư mục WebDAV bằng PROPFIND.
struct WebDAVClient {
    let base: String
    let user: String
    let password: String

    func list(_ path: String, root: String) async throws -> [NasFile] {
        let full = NasPath.escapePath(NasPath.join(root, path))
        guard let url = URL(string: base + "/" + (full.isEmpty ? "" : full + "/")) else {
            throw NasError("Địa chỉ WebDAV không hợp lệ")
        }
        var request = self.request(url)
        request.httpMethod = "PROPFIND"
        request.setValue("1", forHTTPHeaderField: "Depth")
        request.setValue("application/xml; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("""
        <?xml version="1.0"?><d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/><d:getcontentlength/>\
        <d:getlastmodified/></d:prop></d:propfind>
        """.utf8)
        let data = try await send(request)

        let reader = DavReader()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.delegate = reader
        guard parser.parse() else { throw NasError("Không đọc được danh sách WebDAV") }

        let own = NasPath.trim(url.path)
        return reader.entries.compactMap { entry in
            let address = NasPath.trim(URL(string: entry.href)?.path ?? entry.href)
            guard address != own, let name = address.split(separator: "/").last.map(String.init),
                  !name.hasPrefix(".") else { return nil }
            return NasFile(name: name, path: NasPath.join(path, name), isFolder: entry.isFolder,
                           size: entry.size, modified: entry.modified)
        }
    }

    /// `path` tính từ gốc máy chủ.
    func read(_ path: String) async throws -> Data {
        guard let url = URL(string: base + "/" + NasPath.escapePath(path)) else {
            throw NasError("Địa chỉ WebDAV không hợp lệ")
        }
        return try await send(request(url))
    }

    private func request(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        if !user.isEmpty {
            let pair = Data((user + ":" + password).utf8).base64EncodedString()
            request.setValue("Basic " + pair, forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 || status == 403 { throw NasError("Sai tên đăng nhập hoặc mật khẩu WebDAV", isLogin: true) }
        if status == 404 { throw NasError("Không thấy thư mục này trên WebDAV") }
        guard (200..<300).contains(status) else { throw NasError("WebDAV trả lỗi \(status)") }
        return data
    }
}

private final class DavReader: NSObject, XMLParserDelegate {
    struct Entry {
        var href = ""
        var isFolder = false
        var size: Int64 = 0
        var modified: Date?
    }

    private(set) var entries: [Entry] = []
    private var current = Entry()
    private var text = ""

    private static let httpDate: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "GMT")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return f
    }()

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
        if name == "response" { current = Entry() }
        if name == "collection" { current.isFolder = true }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "href": if current.href.isEmpty { current.href = value }
        case "getcontentlength": current.size = Int64(value) ?? 0
        case "getlastmodified": current.modified = Self.httpDate.date(from: value)
        case "response": if !current.href.isEmpty { entries.append(current) }
        default: break
        }
    }
}
