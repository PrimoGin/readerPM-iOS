import SwiftUI

/// Đo tốc độ thật tới từng nơi, mỗi lần 10 giây.
struct SpeedScreen: View {
    private enum Target: String, CaseIterable, Identifiable {
        case internet = "Internet", pikpak = "PikPak", nas = "NAS"
        var id: String { rawValue }
    }

    @Environment(Catalog.self) private var catalog
    @Environment(Playback.self) private var playback
    @State private var target = Target.internet
    @State private var speed = 0.0
    @State private var top = 0.0
    @State private var place = ""
    @State private var ping: Int?
    @State private var note: String?
    @State private var work: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 22) {
            SlideTabs(items: Target.allCases, picked: $target) { $0.rawValue }
                .disabled(work != nil)
                .opacity(work == nil ? 1 : 0.5)
            Spacer(minLength: 0)
            ZStack {
                SpeedDial(speed: speed, isIdle: work == nil && speed == 0)
                VStack(spacing: 2) {
                    Text(String(format: speed < 100 ? "%.1f" : "%.0f", speed).replacingOccurrences(of: ".", with: ","))
                        .font(.system(size: 36, weight: .heavy).monospacedDigit())
                        .contentTransition(.numericText())
                    Text("Mb/s").font(.footnote).foregroundStyle(Palette.textMuted)
                }
                .offset(y: 72)
                .opacity(work == nil && speed == 0 ? 0 : 1)
                if work == nil && speed == 0 { StartButton { start() }.transition(.scale(scale: 0.2).combined(with: .opacity)) }
            }
            .animation(Motion.curve(0.3, 1.4, 0.5, 1, 0.45), value: work == nil)
            .accessibilityElement(children: .contain)
            VStack(spacing: 6) {
                if !place.isEmpty { Text(place) }
                if let ping { Text("Phản hồi \(ping) mili giây") }
                if let note { Text(note).multilineTextAlignment(.center).foregroundStyle(Palette.text) }
            }
            .font(.subheadline)
            .foregroundStyle(Palette.textMuted)
            // Chừa sẵn chỗ để đồng hồ không nhảy lên lúc hiện kết quả.
            .frame(minHeight: 96, alignment: .top)
            Spacer(minLength: 0)
            Button { if work == nil { start() } else { work?.cancel() } } label: {
                Text(work != nil ? "Dừng" : speed == 0 ? "Bắt đầu đo" : "Đo lại")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .accentPlate(in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(PressIn(scale: 0.98))
            Text("Mỗi lần đo tải thử trong 10 giây, mạng nhanh có thể tốn vài trăm MB. Anh nên dùng wifi.")
                .font(.footnote)
                .foregroundStyle(Palette.textMuted)
                .multilineTextAlignment(.center)
        }
        .padding(20)
        .foregroundStyle(Palette.text)
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("Đo tốc độ")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { work?.cancel() }
    }

    /// Nút tròn giữa đồng hồ, vòng sáng thở nhẹ.
    private struct StartButton: View {
        let action: () -> Void
        @State private var glows = false

        var body: some View {
            Button(action: action) {
                Text("Đo").font(.headline.weight(.heavy)).frame(width: 96, height: 96).accentPlate(in: Circle())
                    .background { Circle().fill(Palette.accent.opacity(0.22)).padding(glows ? -14 : 0) }
                    .contentShape(Circle())
            }
            .buttonStyle(PressIn(scale: 0.9))
            .onAppear {
                guard !Motion.isReduced else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { glows = true }
            }
        }
    }

    private func start() {
        guard work == nil else { return }
        speed = 0
        top = 0
        ping = nil
        note = nil
        place = "Đang tìm chỗ để đo…"
        ScreenAwake.set(.speedTest, true)
        work = Task {
            do {
                let meter = ByteMeter()
                let run = try await prepare(meter)
                let begin = Date()
                let pull = Task { try await run() }
                var last: Int64 = 0
                var stamp = begin
                while Date().timeIntervalSince(begin) < 10, !Task.isCancelled, !meter.isDone {
                    try? await Task.sleep(for: .milliseconds(500))
                    let now = Date(), bytes = meter.total
                    let current = Double(bytes - last) * 8 / 1_000_000 / now.timeIntervalSince(stamp)
                    last = bytes
                    stamp = now
                    let shown = [speed, current].filter { $0 > 0 }
                    if !shown.isEmpty { withAnimation { speed = shown.reduce(0, +) / Double(shown.count) } }
                    top = max(top, current)
                }
                pull.cancel()
                let average = Double(meter.total) * 8 / 1_000_000 / Date().timeIntervalSince(begin)
                if meter.total == 0, case let .failure(error) = await pull.result { throw error }
                withAnimation { speed = average }
                note = "Trung bình \(text(average)), cao nhất \(text(top)). " + advice(average)
            } catch {
                place = ""
                note = errorText(error) ?? "Đã dừng."
            }
            ScreenAwake.set(.speedTest, false)
            work = nil
        }
    }

    private func text(_ value: Double) -> String { String(format: "%.0f Mb/s", value) }

    private func advice(_ value: Double) -> String {
        value > 80 ? "Xem 4K thoải mái." : value > 25 ? "Đủ xem Full HD nặng, 4K nhẹ." : value > 8 ? "Đủ xem Full HD." : value > 3 ? "Vừa đủ xem HD." : "Chậm, xem phim dễ bị dừng."
    }

    /// Tìm file để đo và đo thời gian phản hồi; trả về việc tải.
    private func prepare(_ meter: ByteMeter) async throws -> @Sendable () async throws -> Void {
        let start = Date()
        func took() { ping = Int(Date().timeIntervalSince(start) * 1000) }
        switch target {
        case .internet:
            guard let check = URL(string: "https://speed.cloudflare.com/__down?bytes=0"),
                  let big = URL(string: "https://speed.cloudflare.com/__down?bytes=50000000") else { throw URLError(.badURL) }
            _ = try await URLSession.shared.data(from: check)
            let second = Date()
            _ = try await URLSession.shared.data(from: check)
            ping = Int(Date().timeIntervalSince(second) * 1000)
            place = "Máy chủ Cloudflare gần nhất"
            return { try await meter.download(URLRequest(url: big), lines: 4) }
        case .pikpak:
            guard catalog.pikpak.isLoggedIn else { throw NasError("Chưa đăng nhập PikPak.") }
            guard let item = try await biggest([.pikPak(id: "")], recent: .pikPak) else { throw NasError("Chưa thấy phim nào trong kho để đo.") }
            guard let link = try await catalog.links(for: item).first else { throw NasError("PikPak không trả link.") }
            took()
            place = "PikPak"
            var request = URLRequest(url: link.url)
            request.setValue(PikPakAPI.userAgent, forHTTPHeaderField: "User-Agent")
            let ready = request
            return { try await meter.download(ready, lines: 4) }
        case .nas:
            let servers = catalog.nas.servers
            guard !servers.isEmpty else { throw NasError("Chưa thêm NAS.") }
            guard let item = try await biggest(servers.map { .nas(server: $0.id, path: "") }, recent: .nas) else { throw NasError("Chưa thấy phim nào trên NAS để đo.") }
            let from = Date()
            let source = try await catalog.nas.source(server: item.server ?? "", path: item.fileId)
            ping = Int(Date().timeIntervalSince(from) * 1000)
            let server = servers.first { $0.id == item.server }
            place = [server?.name ?? "NAS", catalog.nas.routes[item.server ?? ""]].compactMap { $0 }.joined(separator: " · ")
            return { try await NasDownload.measure(source, meter) }
        }
    }

    /// Phim xem gần nhất có khi đã bị xoá khỏi kho.
    private func isThere(_ item: PlayItem) async -> Bool {
        guard item.source == .nas else { return (try? await catalog.links(for: item))?.isEmpty == false }
        let folder = try? await catalog.list(.nas(server: item.server ?? "", path: NasPath.parent(item.fileId)))
        return folder?.contains { $0.playItem.id == item.id } == true
    }

    /// Phim xem gần nhất, không thì phim to nhất trong mười hai thư mục đầu.
    private func biggest(_ roots: [Folder], recent: PlayItem.Source) async throws -> PlayItem? {
        if let last = playback.history.latest(recent)?.item, await isThere(last) { return last }
        var queue = roots, seen = 0
        var best: LibraryEntry?
        while !queue.isEmpty && seen < 12 {
            let list = try await catalog.list(queue.removeFirst())
            seen += 1
            for entry in list {
                if let folder = entry.folder { queue.append(folder) } else if entry.isVideo && entry.size > (best?.size ?? 0) { best = entry }
            }
            if (best?.size ?? 0) > 1_000_000_000 { break }
        }
        return best?.playItem
    }
}

/// Đếm byte tải về rồi bỏ đi, không ghi ra máy.
final class ByteMeter: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var bytes: Int64 = 0
    private var done = false

    var total: Int64 {
        lock.lock()
        defer { lock.unlock() }
        return bytes
    }

    var isDone: Bool {
        lock.lock()
        defer { lock.unlock() }
        return done
    }

    func add(_ count: Int) {
        lock.lock()
        bytes += Int64(count)
        lock.unlock()
    }

    private func finish() {
        lock.lock()
        done = true
        lock.unlock()
    }

    /// Nhiều kết nối cùng lúc; hết file thì tải lại từ đầu tới khi bị dừng.
    func download(_ request: URLRequest, lines: Int) async throws {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpMaximumConnectionsPerHost = lines
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        defer {
            session.invalidateAndCancel()
            finish()
        }
        var tasks: [URLSessionDataTask] = []
        for i in 0..<lines {
            var part = request
            if i > 0 && request.url?.host != "speed.cloudflare.com" { part.setValue("bytes=\(i * 60_000_000)-", forHTTPHeaderField: "Range") }
            let task = session.dataTask(with: part)
            tasks.append(task)
            task.resume()
        }
        while !Task.isCancelled {
            try await Task.sleep(for: .milliseconds(200))
            if total == 0, let failed = tasks.first(where: { $0.error != nil }) {
                if let status = (failed.response as? HTTPURLResponse)?.statusCode, status >= 400 { throw NasError("Máy chủ trả lỗi \(status), anh thử lại sau nhé.") }
                throw failed.error ?? URLError(.unknown)
            }
            for i in tasks.indices where tasks[i].state == .completed {
                tasks[i] = session.dataTask(with: request)
                tasks[i].resume()
            }
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) { add(data.count) }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        completionHandler((response as? HTTPURLResponse).map { $0.statusCode < 400 } ?? true ? .allow : .cancel)
    }
}
