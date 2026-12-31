import Foundation
import Network
import Observation
import UIKit

/// Danh sách tải về: chạy vài phim một lúc (chọn trong Cài đặt), giữ màn hình sáng, mở lại app thì tải tiếp.
@MainActor
@Observable
final class DownloadManager {
    private(set) var jobs: [DownloadJob] = []
    /// Byte mỗi giây của từng việc đang chạy.
    private(set) var speeds: [UUID: Double] = [:]
    /// Việc đang làm ngoài lúc tải ("Đang nối các mẩu").
    private(set) var notes: [UUID: String] = [:]

    @ObservationIgnored private let catalog: Catalog
    @ObservationIgnored private var tasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var meters: [UUID: DownloadMeter] = [:]
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var lastSave = Date.distantPast
    @ObservationIgnored private var grace = UIBackgroundTaskIdentifier.invalid

    /// Trang cần mở ở tab Trình duyệt để lấy link mới.
    var pageToOpen: URL?

    private static var listFile: URL { DownloadJob.home.appending(path: "list.json") }

    init(catalog: Catalog) {
        self.catalog = catalog
        try? FileManager.default.createDirectory(at: DownloadJob.home, withIntermediateDirectories: true)
        // Phần đang tải không cần vào bản sao lưu iCloud.
        var home = DownloadJob.home
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? home.setResourceValues(values)
        jobs = (try? Data(contentsOf: Self.listFile)).flatMap { try? JSONDecoder().decode([DownloadJob].self, from: $0) } ?? []
        for i in jobs.indices where jobs[i].state == .running { jobs[i].state = .waiting }
    }

    var active: [DownloadJob] { jobs.filter { $0.state != .done } }
    var finished: [DownloadJob] { jobs.filter { $0.state == .done } }

    // MARK: - Thêm

    func add(_ job: DownloadJob) {
        // Bấm hai lần cùng một link: không tải trùng.
        if let i = jobs.firstIndex(where: { $0.state != .done && $0.url == job.url && $0.item == job.item }) {
            if jobs[i].state == .failed { resume(jobs[i].id) }
            return
        }
        // Lần trước đứt vì link hết hạn, giờ bắt lại được link mới: tải tiếp phần đang dở.
        // Lỡ là phim khác hay chất lượng khác thì lúc tải sẽ nhận ra và làm lại từ đầu.
        if let i = jobs.firstIndex(where: { $0.state == .failed && $0.isSameFilm(as: job) }) {
            jobs[i].url = job.url
            jobs[i].audio = job.audio
            jobs[i].headers = job.headers
            jobs[i].kind = job.kind
            jobs[i].page = job.page
            resume(jobs[i].id)
            return
        }
        jobs.insert(job, at: 0)
        save()
        startNext()
    }

    /// File trong kho PikPak, trên NAS hoặc trong Telegram.
    func add(_ entry: LibraryEntry) {
        guard !entry.isFolder, [.pikPak, .nas, .telegram].contains(entry.playItem.source) else { return }
        // Phim trong link chia sẻ phải lưu vào kho rồi mới tải, như bản Android.
        if entry.playItem.source == .pikPak && entry.playItem.server != nil { return }
        // Link thật xin lúc bắt đầu tải; địa chỉ này chỉ để phân biệt.
        guard let mark = URL(string: entry.playItem.source.rawValue.lowercased() + ":///" + NasPath.escape(entry.playItem.id)) else { return }
        add(DownloadJob(name: entry.name, kind: .file, url: mark, item: entry.playItem, size: entry.size))
    }

    // MARK: - Điều khiển

    func pause(_ id: UUID) {
        tasks[id]?.cancel()
        change(id) { $0.state = .paused; $0.message = nil }
        save()
    }

    func resume(_ id: UUID) {
        change(id) { $0.state = .waiting; $0.message = nil }
        save()
        startNext()
    }

    /// Bỏ khỏi danh sách; phim đã tải xong thì vẫn giữ trong máy.
    func remove(_ id: UUID) {
        guard let job = jobs.first(where: { $0.id == id }) else { return }
        let running = tasks[id]
        running?.cancel()
        jobs.removeAll { $0.id == id }
        save()
        Task {
            await running?.value // chờ luồng tải dừng hẳn rồi mới xoá phần dở
            try? FileManager.default.removeItem(at: job.folder)
        }
        startNext()
    }

    func clearFinished() {
        jobs.removeAll { $0.state == .done }
        save()
    }

    /// Vừa đổi số file tải cùng lúc.
    func limitChanged() { startNext() }

    // MARK: - Vào, ra app

    func appBecameActive() {
        endGrace()
        startNext()
    }

    /// iOS cho thêm khoảng nửa phút sau khi rời app; hết giờ thì dừng gọn, mở lại sẽ tải tiếp.
    func appLeft() {
        guard !tasks.isEmpty, grace == .invalid else { return }
        grace = UIApplication.shared.beginBackgroundTask(withName: "downloads") { [weak self] in
            MainActor.assumeIsolated { self?.stopForNow() }
        }
        save()
    }

    private func stopForNow() {
        for id in tasks.keys {
            tasks[id]?.cancel()
            change(id) { if $0.state == .running { $0.state = .waiting } }
        }
        save()
        endGrace()
    }

    private func endGrace() {
        guard grace != .invalid else { return }
        UIApplication.shared.endBackgroundTask(grace)
        grace = .invalid
    }

    // MARK: - Chạy

    private func startNext() {
        // Đang ở ngoài app thì đừng mở việc mới.
        if UIApplication.shared.applicationState != .background {
            // Việc thêm trước tải trước (danh sách xếp mới nhất lên đầu).
            for job in jobs.reversed() where job.state == .waiting && tasks[job.id] == nil && tasks.count < Options.filesAtOnce {
                start(job)
            }
        }
        ScreenAwake.set(.downloads, !tasks.isEmpty)
        if tasks.isEmpty {
            ticker?.cancel()
            ticker = nil
            endGrace()
        } else if ticker == nil {
            ticker = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(700))
                    guard let self else { return }
                    self.tick(0.7)
                }
            }
        }
    }

    private func start(_ job: DownloadJob) {
        let meter = DownloadMeter()
        meters[job.id] = meter
        change(job.id) { $0.state = .running; $0.message = nil }
        tasks[job.id] = Task {
            var problem: Error?
            do { try await runRenewing(job, meter) } catch { problem = error }
            read(job.id)
            tasks[job.id] = nil
            meters[job.id] = nil
            speeds[job.id] = nil
            notes[job.id] = nil
            change(job.id) {
                guard $0.state == .running, let problem else { return }
                if problem is CancellationError || (problem as? URLError)?.code == .cancelled {
                    $0.state = .waiting
                } else {
                    $0.state = .failed
                    $0.message = errorText(problem) ?? "Bị ngắt."
                    if (problem as? DownloadRefused)?.isGone == true, $0.item == nil, $0.progress > 0 {
                        let code = (problem as? DownloadRefused)?.status.map { " (\($0))" } ?? ""
                        $0.message = "Link phim hết hạn giữa chừng\(code), đã giữ \(Int($0.progress * 100))%. "
                            + ($0.page == nil ? "Anh lấy link mới rồi tải lại, app sẽ tải tiếp."
                                : "App đã tự mở lại trang mà chưa lấy được link mới. Anh mở trang rồi bấm tải, app sẽ tải tiếp.")
                    }
                }
            }
            save()
            startNext()
        }
    }

    /// Link hết hạn giữa chừng thì tự lấy link mới rồi tải tiếp, miễn là lần trước có tải thêm được. PikPak thì hỏi kho;
    /// phim trên web thì mở lại trang ở phía sau, đúng như lúc anh tự mở. Trang không cho link mới thì nghỉ nửa phút
    /// rồi thử lại link cũ, vì có máy chủ chỉ tạm từ chối do bị hỏi dồn.
    private func runRenewing(_ first: DownloadJob, _ meter: DownloadMeter) async throws {
        var job = first
        var had: Int64 = -1
        var workers = Options.fileConnections
        /// Số lượt liền nhau không tải thêm được gì.
        var idle = 0
        /// Số lần liền nhau đứt vì mạng hay máy chủ bận mà không tải thêm được gì.
        var breaks = 0
        while true {
            do { return try await run(job, meter, workers: workers) } catch where Self.isPassing(error) {
                try Task.checkCancellation()
                let now = meter.now.bytes
                breaks = now > had ? 1 : breaks + 1
                had = max(had, now)
                // Chưa tải được chút nào thì có khi link hỏng hẳn: báo sớm.
                guard breaks <= (max(had, job.bytes) > 0 ? Self.mostBreaks : 4) else { throw error }
                read(job.id)
                meter.change { $0.note = error is DownloadRefused ? "Máy chủ đang bận, app tự thử lại" : "Mất mạng hoặc máy chủ không trả lời, app tự tải tiếp khi nối lại được" }
                try await Task.sleep(for: .seconds(min(60, Self.breakPause * Double(breaks))))
                meter.change { $0 = DownloadMeter.Reading() }
            } catch let error as DownloadRefused {
                let now = meter.now.bytes
                idle = now > had ? 0 : idle + 1
                had = max(had, now)
                // Trang mở chậm thì lần đầu có thể chưa kịp đưa link: cho thêm một lần nữa.
                guard error.isGone, idle < (job.item == nil ? 2 : 1) else { throw error }
                if job.item?.source == .pikPak { continue }
                read(job.id)
                if let latest = jobs.first(where: { $0.id == job.id }) { job = latest }
                guard job.item == nil, job.progress > 0 else { throw error }
                meter.change { $0.note = "Link hết hạn, app đang tự lấy link mới" }
                if let page = job.page, let new = await LinkFinder.find(page, for: job) {
                    job.url = new.url
                    job.audio = new.audio
                    job.headers = new.headers
                    change(job.id) { $0.url = new.url; $0.audio = new.audio; $0.headers = new.headers }
                    save()
                } else {
                    meter.change { $0.note = "Máy chủ đang từ chối, app nghỉ nửa phút rồi thử lại" }
                    try await Task.sleep(for: .seconds(30))
                }
                try Task.checkCancellation()
                workers = min(3, workers)
                meter.change { $0 = DownloadMeter.Reading() } // lượt mới tự đếm lại phần đã có
            }
        }
    }

    /// Nghỉ giữa hai lần thử, tăng dần tới một phút: 30 lần là chừng 25 phút. Bài thử đổi số này cho nhanh.
    static var breakPause = 5.0
    private static let mostBreaks = 30

    /// Lỗi nhất thời (mất mạng, máy chủ bận): phần đã tải vẫn còn, chờ rồi tải tiếp được.
    nonisolated static func isPassing(_ error: Error) -> Bool {
        if let status = (error as? DownloadRefused)?.status { return status == 408 || status == 429 || (500..<600).contains(status) }
        if error is NWError { return true } // NAS qua FTP
        if let code = (error as? POSIXError)?.code { // NAS qua SMB
            return [.ENETDOWN, .ENETUNREACH, .ENETRESET, .ECONNRESET, .ECONNABORTED, .ECONNREFUSED, .ENOTCONN, .ETIMEDOUT, .EHOSTDOWN, .EHOSTUNREACH, .EPIPE].contains(code)
        }
        guard let code = (error as? URLError)?.code else { return false }
        return [.notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed,
                .dataNotAllowed, .internationalRoamingOff, .callIsActive, .secureConnectionFailed].contains(code)
    }

    private func run(_ job: DownloadJob, _ meter: DownloadMeter, workers: Int) async throws {
        var url = job.url
        var headers = job.headers
        if let item = job.item, item.source == .nas {
            try FileManager.default.createDirectory(at: job.folder, withIntermediateDirectories: true)
            let source = try await catalog.nas.source(server: item.server ?? "", path: item.fileId)
            try finish(job, file: try await NasDownload.run(source, folder: job.folder, meter: meter), sound: nil, name: job.name)
            return
        }
        if let item = job.item, item.source == .telegram {
            try FileManager.default.createDirectory(at: job.folder, withIntermediateDirectories: true)
            try finish(job, file: try await TelegramModel.shared.save(item.fileId, to: job.folder, meter: meter), sound: nil, name: job.name)
            return
        }
        if let item = job.item {
            guard let link = try await catalog.links(for: item).first else { throw DownloadRefused("Không lấy được link.") }
            url = link.url
            headers = ["User-Agent": PikPakAPI.userAgent]
        }
        try FileManager.default.createDirectory(at: job.folder, withIntermediateDirectories: true)

        let file: URL
        var sound: URL?
        var name = job.name
        var whole: (file: URL, name: String?)?
        if job.kind == .file {
            do {
                whole = try await FileDownload.run(url, headers: headers, folder: job.folder, meter: meter)
            } catch is FileDownload.IsPlaylist {
                // Link ghi là file nhưng ruột là danh sách HLS (vài chục KB chữ): tải như HLS.
                change(job.id) { $0.kind = .hls; $0.size = 0 }
                save()
            }
        }
        if let got = whole, let audio = job.audio {
            // Hình và tiếng là hai file: tải thêm tiếng rồi ghép, không nén lại.
            meter.change { $0.note = "Đang tải phần tiếng" }
            let side = job.folder.appending(path: "audio")
            try FileManager.default.createDirectory(at: side, withIntermediateDirectories: true)
            let voice = try await FileDownload.run(audio, headers: headers, folder: side, meter: DownloadMeter()).file
            meter.change { $0.note = "Đang ghép hình với tiếng" }
            let joined = job.folder.appending(path: "joined.mp4")
            if await HLSDownload.combine(got.file, voice, into: joined) {
                file = joined
            } else {
                file = got.file
                sound = voice
            }
            if !Self.isFileType((name as NSString).pathExtension) { name += ".mp4" }
        } else if let got = whole {
            file = got.file
            if (name as NSString).pathExtension.isEmpty || !Self.isFileType((name as NSString).pathExtension) {
                let ext = [url.pathExtension, ((got.name ?? "") as NSString).pathExtension].first { Self.isFileType($0) } ?? "mp4"
                name += "." + ext.lowercased()
            }
        } else {
            if Self.isFileType((name as NSString).pathExtension) { name = (name as NSString).deletingPathExtension }
            let got = try await HLSDownload.run(url, audio: job.audio, headers: headers, folder: job.folder, meter: meter, workers: workers)
            file = got.file
            sound = got.audio
            name += "." + got.ext
            if got.missing > 0 {
                change(job.id) { $0.message = "thiếu \(got.missing) đoạn ngắn máy chủ không còn" }
            }
        }
        try finish(job, file: file, sound: sound, name: name)
    }

    /// Đưa phim đã tải xong vào thư mục readerPM.
    private func finish(_ job: DownloadJob, file: URL, sound: URL?, name: String) throws {
        try Task.checkCancellation()
        // Từ đây chỉ còn đổi chỗ file, không dừng giữa chừng.
        var spot = LocalFiles.freeSpot(Self.safe(name))
        try FileManager.default.moveItem(at: file, to: spot)
        if let sound { try? FileManager.default.moveItem(at: sound, to: LocalFiles.soundFile(for: spot)) }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? spot.setResourceValues(values)
        let size = (try? spot.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        try? FileManager.default.removeItem(at: job.folder)
        read(job.id)
        change(job.id) {
            $0.state = .done
            $0.saved = spot.lastPathComponent
            $0.size = Int64(size)
            $0.bytes = Int64(size)
            $0.date = Date()
        }
        Toasts.shared.show(Privacy.shared.isOn ? "Tải xong một phim" : "Tải xong \(spot.lastPathComponent)")
    }

    private static func isFileType(_ ext: String) -> Bool {
        let e = ext.lowercased()
        return PikPakFile.videoExtensions.contains(e) || PikPakFile.subtitleExtensions.contains(e)
            || ["mp3", "m4a", "aac", "flac", "ogg", "opus", "wav", "zip", "rar", "7z", "pdf", "epub", "txt", "jpg", "png"].contains(e)
    }

    nonisolated static func safe(_ name: String) -> String {
        let clean = String(name.map { "/:\\\n\r".contains($0) ? " " : $0 }).trimmingCharacters(in: .whitespaces)
        let ext = (clean as NSString).pathExtension
        var base = String((clean as NSString).deletingPathExtension.drop { $0 == "." }.prefix(90))
        // Chừa chỗ cho đuôi, số thứ tự và tên file phụ đề đi kèm.
        while LocalFiles.nameSize(base) > 200 { base.removeLast() }
        if base.isEmpty { base = "Video" }
        return ext.isEmpty ? base : base + "." + ext
    }

    // MARK: - Số liệu

    private func tick(_ seconds: Double) {
        for id in meters.keys {
            let before = jobs.first { $0.id == id }?.bytes ?? 0
            let known = speeds[id]
            read(id)
            let after = jobs.first { $0.id == id }?.bytes ?? 0
            // Lần đầu đọc phần đã có sẵn trên đĩa, không phải tốc độ mạng.
            guard let known else {
                speeds[id] = 0
                continue
            }
            speeds[id] = known * 0.7 + Double(max(0, after - before)) / seconds * 0.3
        }
        if Date().timeIntervalSince(lastSave) > 5 { save() }
    }

    private func read(_ id: UUID) {
        guard let now = meters[id]?.now else { return }
        change(id) {
            if now.bytes > 0 { $0.bytes = now.bytes }
            if now.size > 0 { $0.size = now.size }
            if now.totalPieces > 0 {
                $0.pieces = now.pieces
                $0.totalPieces = now.totalPieces
            }
        }
        if notes[id] != now.note { notes[id] = now.note }
    }

    private func change(_ id: UUID, _ edit: (inout DownloadJob) -> Void) {
        guard let i = jobs.firstIndex(where: { $0.id == id }) else { return }
        edit(&jobs[i])
    }

    private func save() {
        lastSave = Date()
        try? JSONEncoder().encode(jobs).write(to: Self.listFile, options: .atomic)
    }
}
