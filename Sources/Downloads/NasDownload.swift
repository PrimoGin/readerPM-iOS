import AMSMB2
import Foundation

/// Cách lấy một file trên NAS về máy. Có tên đăng nhập, không ghi ra log hay ra đĩa.
enum NasSource: Sendable {
    case smb(SMBAccount, path: String)
    case ftp(FTPClient, path: String)
    case webdav(URL, headers: [String: String])
}

struct SMBAccount: Sendable {
    let url: URL
    let share: String
    let user: String
    let password: String
}

/// Một kết nối SMB riêng cho việc tải và đọc từng khúc, không giành với lúc duyệt thư mục.
actor SMBReader {
    private let account: SMBAccount
    private let path: String
    private var manager: SMB2Manager?

    init(_ account: SMBAccount, _ path: String) {
        self.account = account
        self.path = path
    }

    func size() async throws -> Int64 {
        let info = try await retrying { try await $0.attributesOfItem(atPath: self.path) }
        guard let size = (info[.fileSizeKey] as? NSNumber)?.int64Value else { throw NasError("NAS không cho biết dung lượng file") }
        return size
    }

    func read(_ span: ClosedRange<Int64>) async throws -> Data {
        let range: Range<Int64> = span.lowerBound..<(span.upperBound + 1)
        return try await retrying { manager in
            let data: Data = try await manager.contents(atPath: self.path, range: range, progress: nil)
            guard data.count == range.count else { throw NasError("NAS trả thiếu dữ liệu") }
            return data
        }
    }

    func close() {
        manager?.disconnectShare()
        manager = nil
    }

    private func retrying<T>(_ work: (SMB2Manager) async throws -> T) async throws -> T {
        var last: Error = NasError("Không nối được NAS")
        for attempt in 0..<4 {
            try Task.checkCancellation()
            if attempt > 0 { try await Task.sleep(for: .seconds(Double(attempt) * 1.5)) }
            let isFirst = manager == nil
            do { return try await work(try await connected()) } catch {
                if isFirst && NasError.isLogin(error) { throw error }
                last = error
                close()
            }
        }
        throw last
    }

    private func connected() async throws -> SMB2Manager {
        if let manager { return manager }
        let login = URLCredential(user: account.user, password: account.password, persistence: .none)
        guard let made = SMB2Manager(url: account.url, credential: login) else { throw NasError("Địa chỉ NAS không hợp lệ") }
        made.timeout = 20
        try await made.connectShare(name: account.share)
        manager = made
        return made
    }
}

/// Tải file từ NAS, dừng lúc nào cũng tiếp được.
enum NasDownload {
    static func run(_ source: NasSource, folder: URL, meter: DownloadMeter) async throws -> URL {
        switch source {
        case let .webdav(url, headers):
            return try await FileDownload.run(url, headers: headers, folder: folder, meter: meter).file
        case let .smb(account, path):
            let asker = SMBReader(account, path)
            let size: Int64
            do { size = try await asker.size() } catch {
                await asker.close()
                throw error
            }
            await asker.close()
            return try await FileDownload.pieces(size: size, folder: folder, meter: meter, workers: 3) { take in
                let reader = SMBReader(account, path)
                do {
                    try await take { try await reader.read($0) }
                } catch {
                    await reader.close()
                    throw error
                }
                await reader.close()
            }
        case let .ftp(client, path):
            return try await stream(client, path, folder: folder, meter: meter)
        }
    }

    /// Đọc thử để đo tốc độ, không ghi ra máy.
    static func measure(_ source: NasSource, _ meter: ByteMeter) async throws {
        switch source {
        case let .webdav(url, headers):
            var request = URLRequest(url: url)
            for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
            try await meter.download(request, lines: 3)
        case let .smb(account, path):
            let asker = SMBReader(account, path)
            let size = try await asker.size()
            await asker.close()
            let step: Int64 = 2 * 1024 * 1024
            try await withThrowingTaskGroup(of: Void.self) { group in
                for line in 0..<Int64(3) {
                    group.addTask {
                        let reader = SMBReader(account, path)
                        do {
                            var at = size / 3 * line
                            while !Task.isCancelled {
                                if at + step > size { at = 0 }
                                let data = try await reader.read(at...(min(at + step, size) - 1))
                                meter.add(data.count)
                                at += step
                            }
                        } catch {
                            await reader.close()
                            throw error
                        }
                        await reader.close()
                    }
                }
                try await group.waitForAll()
            }
        case let .ftp(client, path):
            while !Task.isCancelled { try await client.pull(path, from: 0) { meter.add($0.count) } }
        }
    }

    /// FTP: một kết nối tải một mạch, đứt thì nối lại từ byte đang dở.
    private static func stream(_ client: FTPClient, _ path: String, folder: URL, meter: DownloadMeter) async throws -> URL {
        let files = FileManager.default
        let part = folder.appending(path: "file.part")
        let mark = folder.appending(path: "ftp-size")
        let size = try await client.size(path)
        let known = (try? String(contentsOf: mark, encoding: .utf8)).flatMap { Int64($0) }
        if size == nil || known != size || !files.fileExists(atPath: part.path) {
            if let size { try FileDownload.checkSpace(size) }
            files.createFile(atPath: part.path, contents: nil)
            try String(size ?? 0).write(to: mark, atomically: true, encoding: .utf8)
        }
        let file = try FileHandle(forWritingTo: part)
        defer { try? file.close() }
        var have = Int64(try file.seekToEnd())
        meter.change { $0.bytes = have; $0.size = size ?? 0 }

        var failures = 0
        while size == nil || have < (size ?? 0) {
            try Task.checkCancellation()
            let before = have
            do {
                try await client.pull(path, from: have) { data in
                    try file.write(contentsOf: data)
                    have += Int64(data.count)
                    let now = have
                    meter.change { $0.bytes = now }
                }
                guard let size else { break } // không biết dung lượng: máy chủ đóng là coi như đủ
                if have < size { throw URLError(.networkConnectionLost) }
            } catch is FTPClient.NoResume {
                try file.truncate(atOffset: 0)
                have = 0
            } catch {
                try Task.checkCancellation()
                if size == nil || NasError.isLogin(error) { throw error }
                failures = have > before ? 1 : failures + 1
                if failures > 4 { throw error }
                try await Task.sleep(for: .seconds(Double(failures) * 1.5))
            }
        }
        if let size, have != size { throw DownloadRefused("File trên NAS vừa thay đổi, anh tải lại nhé.") }
        return part
    }
}
