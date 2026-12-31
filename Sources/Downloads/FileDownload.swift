import Foundation

/// Tải một file bằng nhiều kết nối: cắt thành khúc 4 MB, khúc nào xong ghi ngay vào đúng chỗ và đánh dấu,
/// nên dừng lúc nào cũng tiếp được. Máy chủ không cho tải từng khúc thì tải một mạch, dừng là phải tải lại.
enum FileDownload {
    private static let step: Int64 = 4 * 1024 * 1024

    private struct Plan: Codable {
        var size: Int64
        var tag: String
        var done: Set<Int>
    }

    /// Phát từng khúc cho các kết nối và ghi vào file, mỗi lúc một việc.
    private actor Board {
        private var plan: Plan
        private let planFile: URL
        private let file: FileHandle
        private let meter: DownloadMeter
        private var next = 0
        private let count: Int
        private var saved = Date.distantPast

        init(plan: Plan, planFile: URL, part: URL, meter: DownloadMeter) throws {
            self.plan = plan
            self.planFile = planFile
            self.meter = meter
            count = Int((plan.size + FileDownload.step - 1) / FileDownload.step)
            file = try FileHandle(forWritingTo: part)
            let have = plan.done.reduce(Int64(0)) { $0 + Board.length($1, plan.size) }
            meter.change { $0.size = plan.size; $0.bytes = have }
        }

        private static func length(_ i: Int, _ size: Int64) -> Int64 {
            min(FileDownload.step, size - Int64(i) * FileDownload.step)
        }

        func take() -> (index: Int, range: ClosedRange<Int64>)? {
            while next < count && plan.done.contains(next) { next += 1 }
            guard next < count else { return nil }
            let i = next
            next += 1
            let start = Int64(i) * FileDownload.step
            return (i, start...(start + Board.length(i, plan.size) - 1))
        }

        func put(_ data: Data, at i: Int) throws {
            try file.seek(toOffset: UInt64(Int64(i) * FileDownload.step))
            try file.write(contentsOf: data)
            plan.done.insert(i)
            meter.change { $0.bytes += Int64(data.count) }
            if Date().timeIntervalSince(saved) > 1 { try save() }
        }

        /// Ghi file xuống đĩa trước rồi mới ghi dấu, để mất điện cũng không đánh dấu nhầm khúc chưa có.
        func save() throws {
            try file.synchronize()
            try JSONEncoder().encode(plan).write(to: planFile, options: .atomic)
            saved = Date()
        }

        func close() { try? file.close() }
    }

    /// Link thật ra là danh sách HLS: phải tải bằng `HLSDownload`.
    struct IsPlaylist: Error {}

    /// Trả về file đã tải đủ và đuôi file đoán theo máy chủ. `anything`: nhận mọi loại file, không chỉ phim.
    static func run(_ url: URL, headers: [String: String], folder: URL,
                    meter: DownloadMeter, anything: Bool = false) async throws -> (file: URL, name: String?) {
        let part = folder.appending(path: "file.part")
        let planFile = folder.appending(path: "plan.json")

        let first = try await DownloadNet.head(url, headers)
        let name = first.response.suggestedFilename
        guard (200..<300).contains(first.status) else { throw DownloadNet.refusal(first.status) }
        if first.isHLS { throw IsPlaylist() }
        if (first.response.mimeType ?? "").hasPrefix("text/html") {
            throw DownloadRefused("Link này là trang web, không phải file video. Anh mở bằng tab Trình duyệt để bắt video nhé.")
        }
        let wantsPicture = ["jpg", "jpeg", "png", "gif", "json"].contains(((name ?? "") as NSString).pathExtension.lowercased())
        if first.isNotFilm && !wantsPicture && !anything { throw DownloadRefused("Link này không phải phim, máy chủ trả ảnh hoặc thông báo.") }

        guard let size = first.size, size > 0 else {
            try? FileManager.default.removeItem(at: planFile)
            // Không biết dung lượng thì ít nhất cũng phải còn chỗ trống.
            try checkSpace(first.status == 200 ? max(0, first.response.expectedContentLength) : 0)
            try await whole(url, headers, to: part, meter: meter)
            return (part, name)
        }

        let http = first.response as? HTTPURLResponse
        let tag = http?.value(forHTTPHeaderField: "ETag") ?? http?.value(forHTTPHeaderField: "Last-Modified") ?? ""
        try await dropIfChanged(url, headers, size: size, tag: tag, folder: folder)
        let file = try await pieces(size: size, tag: tag, folder: folder, meter: meter, workers: Options.fileConnections) { take in
            try await take { try await DownloadNet.piece(url, headers, range: $0, again: 2) }
        }
        return (file, name)
    }

    /// Dấu của file khác lần trước: có khi chỉ vì link mới (PikPak), có khi file đã bị thay. Tải lại một mẩu đã có rồi so, khác thì bỏ phần cũ.
    private static func dropIfChanged(_ url: URL, _ headers: [String: String], size: Int64, tag: String, folder: URL) async throws {
        let planFile = folder.appending(path: "plan.json")
        guard var plan = (try? Data(contentsOf: planFile)).flatMap({ try? JSONDecoder().decode(Plan.self, from: $0) }),
              plan.size == size, !plan.tag.isEmpty, !tag.isEmpty, plan.tag != tag, let i = plan.done.max(),
              let file = try? FileHandle(forReadingFrom: folder.appending(path: "file.part")) else { return }
        defer { try? file.close() }
        let start = Int64(i) * step, end = min(start + 65_536, size) - 1
        try file.seek(toOffset: UInt64(start))
        let had = try file.read(upToCount: Int(end - start + 1))
        guard try await DownloadNet.piece(url, headers, range: start...end, again: 2) == had else {
            try FileManager.default.removeItem(at: planFile)
            return
        }
        plan.tag = tag
        try JSONEncoder().encode(plan).write(to: planFile, options: .atomic)
    }

    /// Cách đọc một khúc của file.
    typealias Read = @Sendable (ClosedRange<Int64>) async throws -> Data

    /// Phần chung cho mọi máy chủ đọc được từng khúc. `worker` chạy một lần cho mỗi kết nối: tự mở kết nối,
    /// đưa cách đọc cho `take`, xong thì đóng.
    static func pieces(size: Int64, tag: String = "", folder: URL, meter: DownloadMeter, workers: Int,
                       worker: @escaping @Sendable (_ take: @Sendable (Read) async throws -> Void) async throws -> Void
    ) async throws -> URL {
        guard size > 0 else { throw DownloadRefused("File này trống.") }
        let part = folder.appending(path: "file.part")
        let planFile = folder.appending(path: "plan.json")
        var plan = (try? Data(contentsOf: planFile)).flatMap { try? JSONDecoder().decode(Plan.self, from: $0) }
        // PikPak xin link mới mỗi lần nên ETag có thể khác; cùng dung lượng thì coi là cùng file.
        if plan?.size != size || !FileManager.default.fileExists(atPath: part.path) {
            try checkSpace(size)
            FileManager.default.createFile(atPath: part.path, contents: nil)
            plan = Plan(size: size, tag: tag, done: [])
        }
        let board = try Board(plan: plan ?? Plan(size: size, tag: tag, done: []), planFile: planFile, part: part, meter: meter)
        do {
            try await withThrowingTaskGroup(of: Void.self) { group in
                for _ in 0..<workers {
                    group.addTask {
                        try await worker { read in
                            while let job = await board.take() {
                                try Task.checkCancellation()
                                try await board.put(try await read(job.range), at: job.index)
                            }
                        }
                    }
                }
                try await group.waitForAll()
            }
        } catch {
            try? await board.save()
            await board.close()
            throw error
        }
        try await board.save()
        await board.close()
        return part
    }

    private static func whole(_ url: URL, _ headers: [String: String], to part: URL, meter: DownloadMeter) async throws {
        let watcher = Watcher(meter: meter)
        defer { watcher.stop() }
        let (temp, response) = try await DownloadNet.session(for: url, headers).download(
            for: DownloadNet.request(url, headers), delegate: watcher)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw DownloadNet.refusal(status) }
        try? FileManager.default.removeItem(at: part)
        try FileManager.default.moveItem(at: temp, to: part)
    }

    /// Đọc số byte đã về của lần tải một mạch.
    private final class Watcher: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private let meter: DownloadMeter
        private var timer: DispatchSourceTimer?

        init(meter: DownloadMeter) { self.meter = meter }

        func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
            let timer = DispatchSource.makeTimerSource(queue: .global())
            timer.schedule(deadline: .now() + 0.5, repeating: 0.5)
            timer.setEventHandler { [weak self, weak task] in
                guard let self, let task else { return }
                self.meter.change {
                    $0.bytes = task.countOfBytesReceived
                    $0.size = max(0, task.countOfBytesExpectedToReceive)
                }
            }
            timer.resume()
            self.timer = timer
        }

        func stop() { timer?.cancel() }
    }

    /// Chỗ còn trống trên iPhone; `nil` khi iOS không cho biết.
    static func freeSpace() -> Int64? {
        let info = try? URL.documentsDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let free = info?.volumeAvailableCapacityForImportantUsage, free > 0 else { return nil }
        return free
    }

    static func checkSpace(_ need: Int64) throws {
        guard let free = freeSpace() else { return }
        if free < need + 300_000_000 {
            if need == 0 { throw DownloadRefused("iPhone sắp hết chỗ, chỉ còn \(PikPakFile.sizeText(free)).") }
            throw DownloadRefused("iPhone không đủ chỗ: cần \(PikPakFile.sizeText(need)), còn \(PikPakFile.sizeText(free)).")
        }
    }
}
