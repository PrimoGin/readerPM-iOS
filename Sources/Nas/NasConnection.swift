import AMSMB2
import Foundation

/// Đường vào một NAS: thử wifi nhà trước, không được thì Tailscale; nhớ đường đang dùng hai phút.
actor NasConnection {
    let server: NasServer

    private struct Route {
        let host: String
        let viaTailscale: Bool
        let found = Date()
    }

    private var route: Route?
    private var smb: SMB2Manager?

    init(_ server: NasServer) { self.server = server }

    var routeText: String {
        guard let route else { return "" }
        return route.viaTailscale ? "qua Tailscale" : "qua wifi nhà"
    }

    /// `patient`: lần thử đầu trong màn thêm NAS, chờ lâu hơn vì iPhone có thể đang hỏi quyền mạng cục bộ.
    func list(_ path: String, patient: Bool = false) async throws -> [NasFile] {
        try await retrying { try await self.listOnce(path, patient: patient) }
    }

    /// Tải trọn một file nhỏ (phụ đề).
    func read(_ path: String, limit: Int) async throws -> Data {
        try await retrying { try await self.readOnce(path, limit: limit) }
    }

    /// Vừa rời wifi nhà hoặc NAS ngắt kết nối cũ: dò đường lại một lần.
    private func retrying<T>(_ work: () async throws -> T) async throws -> T {
        let hadRoute = route != nil, hadShare = smb != nil
        do {
            return try await work()
        } catch {
            try Task.checkCancellation()
            reset()
            // Sai mật khẩu mà thử lại thì NAS khoá tài khoản sớm hơn. Kết nối SMB cũ thì có khi chỉ là hết phiên.
            guard hadRoute, hadShare || !NasError.isLogin(error) else { throw friendly(error) }
            do { return try await work() } catch {
                reset()
                throw friendly(error)
            }
        }
    }

    /// Địa chỉ để VLC tự nối thẳng tới NAS.
    func link(_ path: String) async throws -> PlayLink {
        // VLC tự nối, không dò lại được: đường đã nhớ mà vừa rời wifi nhà thì phải biết trước.
        if let route, Date().timeIntervalSince(route.found) > 3,
           try await !TCPLink.answers(route.host, server.actualPort, timeout: route.viaTailscale ? 4 : 1.5) { reset() }
        let host = try await currentHost(patient: false)
        let file = NasPath.escapePath(NasPath.join(server.path, path))
        let port = server.port > 0 && server.port != server.defaultPort ? ":\(server.port)" : ""
        let address: String
        var options: [String] = []
        switch server.kind {
        case .smb:
            address = "smb://\(host)\(port)/\(file)"
            options = [":smb-user=" + (server.user.isEmpty ? "guest" : server.user), ":smb-pwd=" + server.password]
        case .ftp:
            address = "ftp://\(host)\(port)/\(file)"
            if !server.user.isEmpty { options = [":ftp-user=" + server.user, ":ftp-pwd=" + server.password] }
        case .webdav:
            // VLC chỉ nhận mật khẩu HTTP ngay trong địa chỉ.
            let login = server.user.isEmpty
                ? "" : NasPath.escape(server.user) + ":" + NasPath.escape(server.password) + "@"
            address = "\(server.https ? "https" : "http")://\(login)\(host)\(port)/\(file)"
        }
        guard let url = URL(string: address) else { throw NasError("Địa chỉ NAS không hợp lệ") }
        return PlayLink(url: url, options: options)
    }

    /// Địa chỉ đang vào được của NAS, cho qBittorrent.
    func address() async throws -> String { try await currentHost(patient: false) }

    /// Dung lượng của thư mục chia sẻ (chỉ SMB): tổng và còn trống.
    func space() async throws -> (total: Int64, free: Int64)? {
        guard server.kind == .smb else { return nil }
        let (manager, _) = try await openShare(try await currentHost(patient: false))
        let info = try await manager.attributesOfFileSystem(forPath: "/")
        guard let total = (info[.systemSize] as? NSNumber)?.int64Value, let free = (info[.systemFreeSize] as? NSNumber)?.int64Value else { return nil }
        return (total, free)
    }

    /// Cách tải file này về máy. Dò lại đường đi, vì có thể vừa mở lại app ở chỗ khác.
    func source(_ path: String) async throws -> NasSource {
        route = nil
        let host = try await currentHost(patient: false)
        let full = NasPath.join(server.path, path)
        switch server.kind {
        case .smb:
            let parts = full.split(separator: "/", maxSplits: 1).map(String.init)
            let port = server.actualPort == 445 ? "" : ":\(server.actualPort)"
            guard parts.count == 2, let url = URL(string: "smb://\(host)\(port)") else { throw NasError("Địa chỉ NAS không hợp lệ") }
            let user = server.user.isEmpty ? "guest" : server.user
            return .smb(SMBAccount(url: url, share: parts[0], user: user, password: server.password), path: parts[1])
        case .ftp:
            return .ftp(FTPClient(host: host, port: server.actualPort, user: server.user, password: server.password), path: full)
        case .webdav:
            let base = "\(server.https ? "https" : "http")://\(host):\(server.actualPort)"
            guard let url = URL(string: base + "/" + NasPath.escapePath(full)) else { throw NasError("Địa chỉ WebDAV không hợp lệ") }
            let pair = Data((server.user + ":" + server.password).utf8).base64EncodedString()
            return .webdav(url, headers: server.user.isEmpty ? [:] : ["Authorization": "Basic " + pair])
        }
    }

    func reset() {
        route = nil
        smb?.disconnectShare()
        smb = nil
    }

    private func currentHost(patient: Bool) async throws -> String {
        if let route, Date().timeIntervalSince(route.found) < 120 { return route.host }
        let port = server.actualPort
        let homeWait = patient ? (server.tailscale.isEmpty ? 12.0 : 5.0) : 1.5
        if try await TCPLink.answers(server.lan, port, timeout: homeWait) {
            return use(Route(host: server.lan, viaTailscale: false))
        }
        if try await TCPLink.answers(server.tailscale, port, timeout: 6) {
            return use(Route(host: server.tailscale, viaTailscale: true))
        }
        throw NasError(server.tailscale.isEmpty
            ? "Không vào được \(server.name) (\(server.lan), cổng \(port)). Anh xem iPhone có đang dùng wifi nhà không."
            : "Không vào được \(server.name) qua wifi nhà lẫn Tailscale. Anh xem Tailscale trên iPhone đã bật chưa.")
    }

    private func use(_ new: Route) -> String {
        if new.host != route?.host {
            smb?.disconnectShare()
            smb = nil
        }
        route = new
        return new.host
    }

    private func listOnce(_ path: String, patient: Bool) async throws -> [NasFile] {
        let host = try await currentHost(patient: patient)
        switch server.kind {
        case .smb:
            return try await listSMB(path, host: host)
        case .ftp:
            let client = FTPClient(host: host, port: server.actualPort, user: server.user, password: server.password)
            let root = NasPath.trim(server.path)
            return try await client.list(NasPath.join(root, path)).map { file in
                // FTP liệt kê theo đường đầy đủ; phần còn lại của app tính từ thư mục bắt đầu.
                NasFile(name: file.name, path: NasPath.join(path, file.name), isFolder: file.isFolder,
                        size: file.size, modified: file.modified)
            }
        case .webdav:
            let base = "\(server.https ? "https" : "http")://\(host):\(server.actualPort)"
            return try await WebDAVClient(base: base, user: server.user, password: server.password)
                .list(path, root: server.path)
        }
    }

    private func readOnce(_ path: String, limit: Int) async throws -> Data {
        let host = try await currentHost(patient: false)
        switch server.kind {
        case .smb:
            let (manager, base) = try await openShare(host)
            let range: Range<Int64> = 0..<Int64(limit)
            let data: Data = try await manager.contents(atPath: NasPath.join(base, path), range: range, progress: nil)
            return data
        case .ftp:
            return try await FTPClient(host: host, port: server.actualPort, user: server.user, password: server.password)
                .read(NasPath.join(server.path, path))
        case .webdav:
            let base = "\(server.https ? "https" : "http")://\(host):\(server.actualPort)"
            return try await WebDAVClient(base: base, user: server.user, password: server.password)
                .read(NasPath.join(server.path, path))
        }
    }

    /// Nối tới thư mục chia sẻ; trả về cả phần thư mục con ghi kèm trong cấu hình.
    private func openShare(_ host: String) async throws -> (manager: SMB2Manager, base: String) {
        let parts = NasPath.trim(server.path).split(separator: "/", maxSplits: 1).map(String.init)
        guard let share = parts.first else { throw NasError("Chưa nhập tên thư mục chia sẻ của NAS") }
        let manager: SMB2Manager
        if let smb {
            manager = smb
        } else {
            let port = server.actualPort == 445 ? "" : ":\(server.actualPort)"
            let credential = URLCredential(user: server.user.isEmpty ? "guest" : server.user,
                                           password: server.password, persistence: .none)
            guard let url = URL(string: "smb://\(host)\(port)"),
                  let made = SMB2Manager(url: url, credential: credential) else {
                throw NasError("Địa chỉ NAS không hợp lệ")
            }
            made.timeout = 20
            smb = made
            manager = made
        }
        try await manager.connectShare(name: share)
        return (manager, parts.count > 1 ? parts[1] : "")
    }

    private func listSMB(_ path: String, host: String) async throws -> [NasFile] {
        let (manager, base) = try await openShare(host)
        return try await manager.contentsOfDirectory(atPath: NasPath.join(base, path)).compactMap { item in
            guard let name = item[.nameKey] as? String, !name.hasPrefix(".") else { return nil }
            let isFolder = (item[.isDirectoryKey] as? NSNumber)?.boolValue ?? false
            return NasFile(
                name: name,
                path: NasPath.join(path, name),
                isFolder: isFolder,
                size: isFolder ? 0 : (item[.fileSizeKey] as? NSNumber)?.int64Value ?? 0,
                modified: item[.contentModificationDateKey] as? Date
            )
        }
    }

    private func friendly(_ error: Error) -> Error {
        if error is NasError || error is CancellationError { return error }
        if let e = error as? POSIXError {
            switch e.code {
            case .EACCES, .EPERM, .EAUTH, .ECONNREFUSED:
                return NasError("NAS không cho vào. Anh xem lại tên đăng nhập, mật khẩu và quyền của thư mục chia sẻ.")
            case .ENOENT, .ENODEV, .ENXIO:
                return NasError("Không thấy thư mục này trên NAS. Anh xem lại tên thư mục chia sẻ.")
            default:
                return NasError("NAS báo lỗi: \(e.localizedDescription)")
            }
        }
        if let e = error as? URLError {
            switch e.code {
            case .serverCertificateUntrusted, .serverCertificateHasUnknownRoot, .serverCertificateHasBadDate,
                 .secureConnectionFailed:
                return NasError("Chứng chỉ HTTPS của NAS chưa được iPhone tin. Anh thử tắt HTTPS.")
            default:
                return NasError("Không nối được WebDAV: \(e.localizedDescription)")
            }
        }
        return NasError("Không nối được NAS: \(error.localizedDescription)")
    }
}
