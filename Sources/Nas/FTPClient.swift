import Foundation

/// Liệt kê thư mục và tải file nhỏ qua FTP (kiểu bị động). Phát phim thì VLC tự nối FTP, không đi qua đây.
struct FTPClient {
    let host: String
    let port: Int
    let user: String
    let password: String

    /// `path` tính từ thư mục đăng nhập, cùng cách VLC hiểu địa chỉ `ftp://máy/đường/dẫn`.
    func list(_ path: String) async throws -> [NasFile] {
        let control = TCPLink(host: host, port: port)
        defer { control.close() }
        try await login(control, for: path)
        if !path.isEmpty {
            guard try await command(control, "CWD " + path).code < 400 else {
                throw NasError("Không mở được thư mục “\(path)” trên FTP")
            }
        }

        for verb in ["MLSD", "LIST"] {
            let data = try await openData(control)
            defer { data.close() }
            guard try await command(control, verb).code < 400 else { continue }
            let text = String(decoding: try await data.readToEnd(), as: UTF8.self)
            try? await control.send("QUIT\r\n")
            let lines = text.split(whereSeparator: \.isNewline).map(String.init)
            return lines.compactMap { verb == "MLSD" ? Self.machineLine($0, in: path) : Self.humanLine($0, in: path) }
        }
        throw NasError("Máy chủ FTP không cho xem thư mục")
    }

    /// `path` tính từ thư mục đăng nhập.
    func read(_ path: String) async throws -> Data {
        let control = TCPLink(host: host, port: port)
        defer { control.close() }
        try await login(control, for: path)
        let data = try await openData(control)
        defer { data.close() }
        guard try await command(control, "RETR " + path).code < 400 else { throw NasError("Không mở được file trên FTP") }
        return try await data.readToEnd()
    }

    /// Máy chủ không cho tải tiếp từ giữa file.
    struct NoResume: Error {}

    /// `nil` khi máy chủ không cho biết.
    func size(_ path: String) async throws -> Int64? {
        let control = TCPLink(host: host, port: port)
        defer { control.close() }
        try await login(control, for: path)
        let answer = try await command(control, "SIZE " + path)
        guard answer.code == 213 else { return nil }
        return Int64(answer.text.dropFirst(4).trimmingCharacters(in: .whitespaces))
    }

    /// Tải file lớn từ byte `start`, có tới đâu đưa ra tới đó.
    func pull(_ path: String, from start: Int64, each: (Data) throws -> Void) async throws {
        let control = TCPLink(host: host, port: port)
        defer { control.close() }
        try await login(control, for: path)
        let data = try await openData(control)
        defer { data.close() }
        if start > 0 {
            guard try await command(control, "REST \(start)").code == 350 else { throw NoResume() }
        }
        guard try await command(control, "RETR " + path).code < 400 else { throw NasError("Không mở được file trên FTP") }
        while let more = try await data.chunk() {
            try Task.checkCancellation()
            if !more.isEmpty { try each(more) }
        }
    }

    private func login(_ control: TCPLink, for path: String) async throws {
        guard !path.contains("\n"), !path.contains("\r") else { throw NasError("Đường dẫn có ký tự lạ") }
        try await control.open(timeout: 10)
        guard try await reply(control).code < 400 else { throw NasError("Máy chủ FTP từ chối kết nối") }

        var answer = try await command(control, "USER " + (user.isEmpty ? "anonymous" : user))
        if answer.code == 331 {
            answer = try await command(control, "PASS " + (user.isEmpty ? "readerpm@" : password))
        }
        guard (200..<300).contains(answer.code) else {
            throw NasError("Sai tên đăng nhập hoặc mật khẩu FTP", isLogin: true)
        }
        _ = try await command(control, "OPTS UTF8 ON")
        _ = try await command(control, "TYPE I")
    }

    private func command(_ link: TCPLink, _ text: String) async throws -> (code: Int, text: String) {
        try await link.send(text + "\r\n")
        return try await reply(link)
    }

    /// Trả lời nhiều dòng mở bằng "220-" và kết thúc bằng "220 ".
    private func reply(_ link: TCPLink) async throws -> (code: Int, text: String) {
        let first = try await link.line()
        guard let code = Int(first.prefix(3)) else { throw NasError("Máy chủ FTP trả lời lạ") }
        var last = first
        if first.dropFirst(3).first == "-" {
            repeat { last = try await link.line() } while !last.hasPrefix("\(code) ")
        }
        return (code, last)
    }

    private func openData(_ control: TCPLink) async throws -> TCPLink {
        var dataPort: Int?
        let extended = try await command(control, "EPSV")
        if extended.code == 229, let m = extended.text.firstMatch(of: #/\(\|\|\|(\d+)\|\)/#) {
            dataPort = Int(m.1)
        } else {
            let passive = try await command(control, "PASV")
            if passive.code == 227, let m = passive.text.firstMatch(of: #/(\d+),(\d+),(\d+),(\d+),(\d+),(\d+)/#),
               let high = Int(m.5), let low = Int(m.6) {
                dataPort = high * 256 + low // địa chỉ trong trả lời hay sai khi đi qua Tailscale, nên dùng lại máy đang nối
            }
        }
        guard let dataPort else { throw NasError("Máy chủ FTP không mở được đường truyền dữ liệu") }
        let link = TCPLink(host: host, port: dataPort)
        try await link.open(timeout: 10)
        return link
    }

    /// "type=dir;size=0;modify=20240102030405; Phim bộ"
    static func machineLine(_ line: String, in folder: String) -> NasFile? {
        guard let space = line.firstIndex(of: " ") else { return nil }
        let name = String(line[line.index(after: space)...])
        var facts: [String: String] = [:]
        for fact in line[..<space].split(separator: ";") {
            let pair = fact.split(separator: "=", maxSplits: 1)
            if pair.count == 2 { facts[pair[0].lowercased()] = String(pair[1]) }
        }
        let type = facts["type"]?.lowercased() ?? ""
        guard type == "dir" || type == "file", !name.hasPrefix(".") else { return nil }
        return NasFile(
            name: name,
            path: NasPath.join(folder, name),
            isFolder: type == "dir",
            size: Int64(facts["size"] ?? "") ?? 0,
            modified: facts["modify"].flatMap { stamp.date(from: String($0.prefix(14))) }
        )
    }

    /// Máy chủ cũ: "drwxr-xr-x 2 a b 4096 Jan 1 12:00 Phim bộ"
    static func humanLine(_ line: String, in folder: String) -> NasFile? {
        // Tên người dùng, tên nhóm có thể có dấu cách: tìm theo dung lượng đứng ngay trước ngày. Ngày viết lạ thì đếm cột như cũ.
        let dated = #/([-dl])\S+\s+\d+\s+\S.*?\s(\d+)\s+(?:\p{L}{3,9}\.?\s+\d{1,2}|\d{1,2}\s+\p{L}{3,9}\.?)\s+(?:\d{1,2}:\d{2}|\d{4}) (.+)/#
        guard let m = line.wholeMatch(of: dated) ?? line.wholeMatch(of: #/([-dl])\S+\s+\d+\s+\S+\s+\S+\s+(\d+)\s+\S+\s+\S+\s+\S+ (.+)/#) else {
            return nil
        }
        let name = String(m.3)
        guard !name.hasPrefix("."), m.1 != "l" else { return nil }
        return NasFile(name: name, path: NasPath.join(folder, name), isFolder: m.1 == "d",
                       size: Int64(m.2) ?? 0, modified: nil)
    }

    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMddHHmmss"
        return f
    }()
}
