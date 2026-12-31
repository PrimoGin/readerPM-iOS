import SwiftUI
import WebKit

/// Dung lượng của kho, NAS và những thứ app đang giữ trên iPhone.
struct StorageScreen: View {
    private struct Part: Identifiable {
        let id: String
        let name: String
        let note: String
        let folders: [URL]
        var size: Int64?
    }

    @Environment(PikPakModel.self) private var pikpak
    @Environment(NasModel.self) private var nas
    @Environment(DownloadManager.self) private var downloads
    @Environment(Playback.self) private var playback
    @State private var free: Int64 = 0
    @State private var films: Int64?
    @State private var cloud: (total: Int64, used: Int64)?
    @State private var shares: [String: (total: Int64, free: Int64)] = [:]
    @State private var cleaning: Part?
    @State private var parts: [Part] = [
        Part(id: "web", name: "Bộ nhớ tạm của trang web", note: "Vẫn giữ đăng nhập các trang",
             folders: [.cachesDirectory.appending(path: (Bundle.main.bundleIdentifier ?? "") + "/WebKit")]),
        Part(id: "translations", name: "Phụ đề đã dịch", note: "Xoá thì lần sau phải dịch lại",
             folders: [.cachesDirectory.appending(path: "translations")]),
        Part(id: "heard", name: "Phụ đề AI đã nghe", note: "Xoá thì lần sau phải nghe và dịch lại",
             folders: [.applicationSupportDirectory.appending(path: "nghe")]),
        Part(id: "subtitles", name: "Thư mục phụ đề", note: "Xoá hết file trong thư mục Phu de, cả file anh tự chép vào", folders: [SavedSubtitles.folder]),
        Part(id: "movies", name: "Thông tin phim và ảnh bìa", note: "Tra theo mã phim", folders: [MovieLibrary.home]),
        Part(id: "python", name: "Bộ nhớ tạm của yt-dlp", note: "Tự tạo lại khi dùng",
             folders: [.cachesDirectory.appending(path: "pycache"), .cachesDirectory.appending(path: "yt-dlp")]),
        Part(id: "temp", name: "File tạm", note: "Danh sách phim web, phần thừa", folders: [.applicationSupportDirectory.appending(path: "playlists")]),
    ]

    var body: some View {
        List {
            Group {
            Section("Kho") {
                if pikpak.isLoggedIn { meter("PikPak", used: cloud?.used, total: cloud?.total) }
                ForEach(nas.servers.filter { $0.kind == .smb }) { server in
                    let s = shares[server.id]
                    meter(server.name, used: s.map { $0.total - $0.free }, total: s?.total)
                }
                value("iPhone còn trống", free)
            }
            Section {
                value("Phim trong thư mục readerPM", films)
                value("Phần đang tải dở", downloads.active.reduce(Int64(0)) { $0 + $1.bytes })
                value("Mô hình nghe", SpeechModel.allCases.filter(\.isReady).reduce(Int64(0)) { $0 + $1.parts.reduce(0) { $0 + $1.size } })
            } header: { Text("Trên iPhone") } footer: { Text("Xoá mô hình ở Cài đặt → Phụ đề → Mô hình nghe. Xoá phim ở Thư viện → Trên máy; bỏ việc tải dở ở tab Tải về.") }
            Section("Dọn được") {
                ForEach(parts) { part in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(part.name)
                            Text(part.note).font(.footnote).foregroundStyle(Palette.textMuted)
                        }
                        Spacer()
                        Text(part.size.map(PikPakFile.sizeText) ?? "…").font(.subheadline.monospacedDigit()).foregroundStyle(Palette.textMuted)
                        Button("Dọn") { cleaning = part }
                            .buttonStyle(.bordered)
                            .disabled((part.size ?? 0) == 0)
                    }
                }
            }
            }
            .listRowBackground(Palette.surface)
            .listRowSeparatorTint(Palette.border)
        }
        .tint(Palette.tabActive)
        .foregroundStyle(Palette.text)
        .scrollContentBackground(.hidden)
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("Dung lượng")
        .navigationBarTitleDisplayMode(.inline)
        .task { await measure() }
        .task {
            if pikpak.isLoggedIn { cloud = try? await pikpak.quota() }
            for server in nas.servers { shares[server.id] = try? await nas.space(server: server.id) }
        }
        .asksToDelete($cleaning, title: { "Dọn “\($0.name)”?" }, message: { $0.note }, confirm: "Dọn") { clean($0) }
    }

    private func value(_ name: String, _ size: Int64?) -> some View {
        HStack {
            Text(name)
            Spacer()
            Text(size.map(PikPakFile.sizeText) ?? "…").font(.subheadline.monospacedDigit()).foregroundStyle(Palette.textMuted)
        }
    }

    @ViewBuilder private func meter(_ name: String, used: Int64?, total: Int64?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(name)
                Spacer()
                if let used, let total, total > 0 {
                    Text(PikPakFile.sizeText(used) + " / " + PikPakFile.sizeText(total)).font(.subheadline.monospacedDigit()).foregroundStyle(Palette.textMuted)
                } else {
                    Text("chưa đọc được").font(.subheadline).foregroundStyle(Palette.textMuted)
                }
            }
            if let used, let total, total > 0 {
                let share = min(1, Double(used) / Double(total))
                ProgressView(value: share).tint(share > 0.9 ? Palette.tabActive : Palette.accent2)
            }
        }
        .padding(.vertical, 4)
    }

    private func measure() async {
        free = (try? URL.documentsDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage ?? 0
        films = await Self.size([URL.documentsDirectory])
        for i in parts.indices { parts[i].size = await Self.size(parts[i].folders + (parts[i].id == "temp" ? [.temporaryDirectory] : [])) }
    }

    /// Chạy ngoài luồng chính vì có thể có hàng nghìn file.
    private static func size(_ folders: [URL]) async -> Int64 {
        await Task.detached {
            var sum: Int64 = 0
            for folder in folders {
                guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.totalFileAllocatedSizeKey]) else { continue }
                while let file = files.nextObject() as? URL {
                    sum += Int64((try? file.resourceValues(forKeys: [.totalFileAllocatedSizeKey]))?.totalFileAllocatedSize ?? 0)
                }
            }
            return sum
        }.value
    }

    private func clean(_ part: Part) {
        Task {
            switch part.id {
            case "web":
                // Chỉ bộ nhớ tạm; cookie và dữ liệu đăng nhập giữ nguyên.
                await WKWebsiteDataStore.default().removeData(
                    ofTypes: [WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache, WKWebsiteDataTypeFetchCache], modifiedSince: .distantPast)
            case "movies":
                MovieLibrary.shared.clear()
            case "temp":
                // Đang xem hoặc đang tải thì file tạm còn cần.
                let film = playback.current?.item
                var keeps = Set(downloads.active.filter { $0.url.isFileURL }.map { $0.url.lastPathComponent })
                if let film, film.source == .web { keeps.formUnion([URL(string: film.fileId)?.lastPathComponent ?? "", "hls-proxy"]) }
                if WebDownloads.shared.isBusy { keeps.insert("tai-trang") }
                for folder in part.folders {
                    for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
                    where !keeps.contains(file.lastPathComponent) { try? FileManager.default.removeItem(at: file) }
                }
                if TSConverter.shared.working == nil {
                    for file in (try? FileManager.default.contentsOfDirectory(at: .temporaryDirectory, includingPropertiesForKeys: nil)) ?? []
                    where !keeps.contains(file.lastPathComponent) {
                        try? FileManager.default.removeItem(at: file)
                    }
                }
            default:
                part.folders.forEach { try? FileManager.default.removeItem(at: $0) }
            }
            await measure()
        }
    }
}
