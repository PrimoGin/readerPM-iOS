import Foundation
import Observation

/// Danh sách NAS đã thêm và cổng gọi tới từng máy.
@MainActor
@Observable
final class NasModel {
    private(set) var servers: [NasServer]
    /// Đang đi đường nào tới từng máy ("qua wifi nhà").
    private(set) var routes: [String: String] = [:]

    @ObservationIgnored private var connections: [String: NasConnection] = [:]
    @ObservationIgnored private var torrents: [String: QBittorrent] = [:]

    init() { servers = NasServer.loadAll() }

    func list(server id: String, path: String) async throws -> [NasFile] {
        let connection = try connection(id)
        let files = try await connection.list(path)
        routes[id] = await connection.routeText
        return files
    }

    func link(server id: String, path: String) async throws -> PlayLink {
        try await connection(id).link(path)
    }

    /// NAS đầu tiên có khai báo qBittorrent.
    var torrentServer: NasServer? { servers.first(where: \.hasQBittorrent) }

    func qbittorrent(_ server: NasServer) throws -> QBittorrent {
        if let known = torrents[server.id] { return known }
        let made = Self.client(server, (try? connection(server.id)) ?? NasConnection(server))
        torrents[server.id] = made
        return made
    }

    private static func client(_ server: NasServer, _ connection: NasConnection) -> QBittorrent {
        QBittorrent(user: server.qbUser ?? "", password: server.qbPassword ?? "", port: server.qbPort ?? 0) { try await connection.address() }
    }

    /// Thử qBittorrent với thông tin vừa nhập, chưa lưu.
    func testQBittorrent(_ server: NasServer) async throws -> String {
        let connection = NasConnection(server)
        let version = try await Self.client(server, connection).version()
        await connection.reset()
        return version
    }

    func space(server id: String) async throws -> (total: Int64, free: Int64)? { try await connection(id).space() }

    /// File của qBittorrent ghi theo đường dẫn trên NAS; tìm nó trong thư mục chia sẻ bằng cách thử từng đoạn cuối.
    func find(_ path: String, on id: String) async throws -> NasFile { try await find(path, in: connection(id)) }

    func find(_ path: String, in connection: NasConnection) async throws -> NasFile {
        let parts = NasPath.trim(path).split(separator: "/").map(String.init)
        // Hai lượt: NAS bận hoặc mạng chập chờn một nhịp thì lượt đầu có thể trượt oan.
        for round in 0..<2 {
            for start in parts.indices {
                let folder = NasPath.parent(parts[start...].joined(separator: "/"))
                do {
                    if let file = try await connection.list(folder).first(where: { $0.name == parts.last }) { return file }
                } catch {
                    // Thư mục gốc lúc nào cũng có: không mở được thì là lỗi mạng, báo đúng lỗi đó.
                    if folder.isEmpty && round == 1 { throw error }
                }
            }
        }
        throw NasError("Không thấy file này trong thư mục chia sẻ. Thư mục tải của qBittorrent cần nằm trong thư mục chia sẻ của NAS.")
    }

    func source(server id: String, path: String) async throws -> NasSource {
        try await connection(id).source(path)
    }

    func read(server id: String, path: String, limit: Int) async throws -> Data {
        try await connection(id).read(path, limit: limit)
    }

    /// Nối thử với thông tin vừa nhập, chưa lưu. Trả về "thấy 12 mục, qua wifi nhà".
    func test(_ server: NasServer) async throws -> String {
        let connection = NasConnection(server)
        let count = try await connection.list("", patient: true).count
        let route = await connection.routeText
        await connection.reset()
        return "thấy \(count) mục, \(route)"
    }

    func save(_ server: NasServer) throws {
        var list = servers
        if let i = list.firstIndex(where: { $0.id == server.id }) { list[i] = server } else { list.append(server) }
        try store(list)
        forget(server.id)
    }

    func remove(_ id: String) throws {
        try store(servers.filter { $0.id != id })
        forget(id)
    }

    private func store(_ list: [NasServer]) throws {
        try NasServer.saveAll(list)
        servers = list
    }

    private func forget(_ id: String) {
        routes[id] = nil
        torrents[id] = nil
        if let old = connections.removeValue(forKey: id) { Task { await old.reset() } }
    }

    private func connection(_ id: String) throws -> NasConnection {
        if let c = connections[id] { return c }
        guard let server = servers.first(where: { $0.id == id }) else {
            throw NasError("NAS này không còn trong app.")
        }
        let made = NasConnection(server)
        connections[id] = made
        return made
    }
}

/// Dò các máy trong wifi nhà có mở một cổng.
enum NasScanner {
    static func scan(port: Int) async throws -> [String] {
        guard let own = wifiAddress(), let dot = own.lastIndex(of: ".") else {
            throw NasError("Chưa thấy wifi. Anh nối iPhone vào wifi nhà rồi tìm lại.")
        }
        let prefix = String(own[...dot])
        var found: [Int] = []
        for start in stride(from: 1, to: 255, by: 64) {
            try Task.checkCancellation()
            found += try await withThrowingTaskGroup(of: Int?.self) { group in
                for last in start..<min(start + 64, 255) {
                    group.addTask {
                        try await TCPLink.answers(prefix + "\(last)", port, timeout: 1.2) ? last : nil
                    }
                }
                var hits: [Int] = []
                for try await hit in group { if let hit { hits.append(hit) } }
                return hits
            }
        }
        return found.sorted().map { prefix + "\($0)" }
    }

    private static func wifiAddress() -> String? {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return nil }
        defer { freeifaddrs(first) }
        var next = first
        while let item = next {
            next = item.pointee.ifa_next
            guard let address = item.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  String(cString: item.pointee.ifa_name) == "en0" else { continue }
            var text = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(address, socklen_t(address.pointee.sa_len), &text, socklen_t(text.count),
                           nil, 0, NI_NUMERICHOST) == 0 {
                return String(cString: text)
            }
        }
        return nil
    }
}
