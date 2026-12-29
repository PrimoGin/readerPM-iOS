import SwiftUI

/// Tab Tải về (minh hoạ số 3).
struct DownloadsView: View {
    @Environment(NasModel.self) private var nas
    @Environment(DownloadManager.self) private var downloads
    @Environment(Playback.self) private var playback
    @State private var link = ""
    @State private var message: String?
    @State private var removing: DownloadJob?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    input
                    if let server = nas.torrentServer {
                        NavigationLink { TorrentScreen(server: server) } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "externaldrive.connected.to.line.below").foregroundStyle(Palette.accent2)
                                Text("qBittorrent trên " + server.name)
                                Spacer()
                                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.textMuted)
                            }
                            .padding(.horizontal, 16)
                            .frame(minHeight: 56)
                            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
                        }
                    }
                    if !downloads.active.isEmpty {
                        Text("Đang tải").font(.headline)
                        VStack(spacing: 10) { ForEach(downloads.active) { job in running(job) } }
                        Text("Giữ app mở khi đang tải. Thoát ra thì tạm dừng, mở lại sẽ tải tiếp.")
                            .font(.footnote)
                            .foregroundStyle(Palette.textMuted)
                    }
                    if !downloads.finished.isEmpty {
                        HStack {
                            Text("Đã xong").font(.headline)
                            Spacer()
                            Button("Dọn danh sách") { downloads.clearFinished() }
                                .font(.footnote)
                                .foregroundStyle(Palette.textMuted)
                                .frame(minHeight: 44)
                        }
                        VStack(spacing: 0) {
                            ForEach(downloads.finished) { job in
                                finished(job)
                                if job.id != downloads.finished.last?.id { Divider().overlay(Palette.border) }
                            }
                        }
                        .padding(.horizontal, 16)
                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
                        Text("Phim nằm ở Thư viện → Trên máy. Trong app Tệp là Trên iPhone → readerPM.")
                            .font(.footnote)
                            .foregroundStyle(Palette.textMuted)
                    }
                    if downloads.jobs.isEmpty {
                        Text("Chưa tải gì. Bắt video ở tab Trình duyệt, hoặc giữ tay vào một phim PikPak hoặc NAS rồi chọn Tải về máy.")
                            .foregroundStyle(Palette.textMuted)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.text)
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("Tải về")
            .toolbarBackground(Palette.background, for: .navigationBar)
        }
        .asksToDelete($removing, title: { Privacy.shared.isOn ? "Bỏ tải phim này?" : "Bỏ tải “\($0.name)”?" }, message: { _ in "Phần đã tải sẽ bị xoá." },
                      confirm: "Bỏ tải", cancel: "Để đó") { downloads.remove($0.id) }
    }

    private var input: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                TextField("", text: $link, prompt: Text("Dán link video (mp4, m3u8…)").foregroundStyle(Palette.textMuted))
                    .keyboardType(.URL)
                    .submitLabel(.go)
                    .onSubmit(add)
                    .clearable($link)
                    .modifier(FieldBox())
                Button(action: add) {
                    Text("Tải")
                        .font(.body.weight(.semibold))
                        .frame(width: 72, height: 52)
                        .accentPlate(in: RoundedRectangle(cornerRadius: 14))
                }
            }
            if let message { Text(message).font(.footnote).foregroundStyle(Palette.tabActive) }
        }
    }

    private func add() {
        let text = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else {
            message = "Link phải bắt đầu bằng http."
            return
        }
        message = nil
        link = ""
        let last = (url.lastPathComponent.removingPercentEncoding ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let isHLS = url.pathExtension.lowercased() == "m3u8"
        let name = isHLS ? (last as NSString).deletingPathExtension : last
        downloads.add(DownloadJob(name: name.isEmpty ? url.host ?? "Video" : name, kind: isHLS ? .hls : .file, url: url))
        Toasts.shared.show("Đã bắt đầu tải")
    }

    // MARK: - Các dòng

    private func running(_ job: DownloadJob) -> some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 7) {
                Text(job.name).lineLimit(2).truncationMode(.middle).secret()
                ProgressView(value: job.progress).tint(job.state == .failed ? Palette.textMuted : Palette.accent)
                Text(status(job))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(job.state == .failed ? Palette.tabActive : Palette.textMuted)
            }
            .padding(.trailing, 6)
            if job.state == .failed, job.item == nil, let page = job.page {
                icon("globe", "Mở lại trang của \(job.name)") { downloads.pageToOpen = page }
            }
            if job.state == .failed {
                icon("arrow.clockwise", "Tải tiếp \(job.name)") { downloads.resume(job.id) }
            } else {
                let runs = job.state == .running || job.state == .waiting
                Button { if runs { downloads.pause(job.id) } else { downloads.resume(job.id) } } label: {
                    PlayPauseIcon(isPlaying: runs, size: 14).frame(width: 44, height: 44).background(Palette.surfaceRaised, in: Circle()).contentShape(Circle())
                }
                .buttonStyle(PressIn(scale: 0.88))
                .accessibilityLabel((runs ? "Tạm dừng " : "Tải tiếp ") + job.name)
            }
            icon("xmark", "Bỏ tải \(job.name)") { removing = job }
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.vertical, 14)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
    }

    private func status(_ job: DownloadJob) -> String {
        switch job.state {
        case .waiting: return job.progress > 0 ? "\(percent(job)) · đang chờ" : "Đang chờ"
        case .paused: return "\(percent(job)) · đã tạm dừng"
        case .failed: return job.message ?? "Chưa tải được"
        case .done: return "Xong"
        case .running:
            if let note = downloads.notes[job.id] { return note }
            guard job.progress > 0 else { return "Đang bắt đầu" }
            var parts = [percent(job)]
            if let speed = downloads.speeds[job.id], speed > 1000 {
                parts.append(PikPakFile.sizeText(Int64(speed)) + "/s")
                // HLS không biết trước dung lượng: đoán theo phần đã tải.
                let total = job.size > 0 ? Double(job.size) : Double(job.bytes) / job.progress
                let left = (total - Double(job.bytes)) / speed
                if left.isFinite && left > 0 && left < 360_000 {
                    parts.append("còn " + PikPakFile.durationText(Int64(left)))
                }
            }
            return parts.joined(separator: " · ")
        }
    }

    private func percent(_ job: DownloadJob) -> String { "\(Int(job.progress * 100))%" }

    @ViewBuilder private func finished(_ job: DownloadJob) -> some View {
        let exists = job.saved.map { FileManager.default.fileExists(atPath: LocalFiles.url($0).path) } ?? false
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 3) {
                Text(job.saved ?? job.name).lineLimit(2).truncationMode(.middle).secret()
                Text(exists
                    ? ([PikPakFile.sizeText(job.size), job.date.formatted(.relative(presentation: .named).locale(Locale(identifier: "vi")))]
                        + (job.message.map { [$0] } ?? [])).joined(separator: " · ")
                    : "Đã xoá khỏi máy")
                    .font(.footnote)
                    .foregroundStyle(Palette.textMuted)
            }
            Spacer(minLength: 0)
            if exists, let saved = job.saved {
                if PikPakFile.videoExtensions.contains((saved as NSString).pathExtension.lowercased()) {
                    icon("play.fill", "Mở \(saved)") {
                        playback.play(PlayItem(source: .local, fileId: saved, folderId: "", name: saved))
                    }
                }
                ShareLink(item: LocalFiles.url(saved)) {
                    Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Chia sẻ \(saved)")
            }
        }
        .frame(minHeight: 64)
    }

    private func icon(_ name: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }
}
