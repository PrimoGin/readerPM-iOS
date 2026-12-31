import SwiftUI

/// Nút "+": dán link chia sẻ PikPak để mở xem, hoặc link thường/magnet để PikPak tự tải.
struct AddLinksSheet: View {
    /// Link điền sẵn (bấm từ trình duyệt).
    var initial = ""
    /// Gọi khi đóng mà trong kho có thể đã có thêm phim.
    let onAdded: () -> Void

    @Environment(PikPakModel.self) private var pikpak
    @Environment(NasModel.self) private var nas
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var busy = false
    @State private var message: String?
    @State private var tasks: [PikPakTask]?
    @State private var added = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    input
                    taskList
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.text)
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("Thêm vào PikPak")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } } }
        }
        .tint(Palette.tabActive)
        .captchaSheet(pikpak, active: true)
        .task {
            while !Task.isCancelled {
                var rest = 6.0
                do { tasks = try await pikpak.offlineTasks() } catch PikPakError.sessionExpired, PikPakError.needCaptcha {
                    return // hỏi nữa thì tấm xác minh lại bật lên
                } catch is PikPakError {
                    rest = 30 // PikPak đang bận: hỏi thưa ra
                } catch {}
                try? await Task.sleep(for: .seconds(rest))
            }
        }
        .onAppear {
            pikpak.captchaInSheet = true
            if text.isEmpty { text = initial }
        }
        .onDisappear {
            pikpak.captchaInSheet = false
            if added { onAdded() }
        }
    }

    // MARK: - Dán link

    private var input: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Link chia sẻ PikPak thì mở ra xem luôn. Link tải và magnet thì PikPak tự tải về kho, iPhone không phải tải.")
                .font(.subheadline)
                .foregroundStyle(Palette.textMuted)
            TextField("", text: $text, prompt: Text("Mỗi dòng một link").foregroundStyle(Palette.textMuted), axis: .vertical)
                .lineLimit(2...6)
                .keyboardType(.URL)
                .padding(.vertical, 12)
                .clearable($text)
                .modifier(FieldBox())
            HStack(spacing: 10) {
                PasteButton(payloadType: String.self) { parts in
                    let pasted = parts.joined(separator: "\n")
                    Task { @MainActor in text = text.isEmpty ? pasted : text + "\n" + pasted }
                }
                .tint(Palette.surfaceRaised)
                Button(action: submit) {
                    HStack(spacing: 10) {
                        if busy { ProgressView() }
                        Text(opensOnly ? "Mở xem" : "Thêm").font(.body.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .accentPlate(in: RoundedRectangle(cornerRadius: 14))
                }
                .disabled(busy)
            }
            if let server = nas.torrentServer {
                let magnets = PastedLinks(text).downloads.filter { $0.lowercased().hasPrefix("magnet:") }
                if !magnets.isEmpty {
                    Button {
                        work {
                            let client = try nas.qbittorrent(server)
                            for magnet in magnets {
                                try await client.add(magnet)
                                text = PastedLinks.without(magnet, in: text)
                            }
                            message = "Đã gửi \(magnets.count) magnet về \(server.name). Xem tiến độ ở tab Tải về."
                        }
                    } label: {
                        Text("Gửi về \(server.name) (qBittorrent)")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .disabled(busy)
                }
            }
            if let message { Text(message).font(.subheadline) }
        }
    }

    /// Chỉ có một link chia sẻ: bấm là mở ra xem.
    private var opensOnly: Bool {
        let links = PastedLinks(text)
        return links.shares.count == 1 && links.downloads.isEmpty
    }

    private func submit() {
        let links = PastedLinks(text)
        guard !links.isEmpty else {
            message = "Chưa thấy link nào. Link phải bắt đầu bằng http, magnet hoặc ed2k."
            return
        }
        work {
            var sent = 0
            for link in links.downloads {
                try await pikpak.addOffline(link)
                sent += 1
                added = true
                message = "Đã gửi \(sent) link cho PikPak tải."
                text = PastedLinks.without(link, in: text)
            }
            text = ""
            if links.shares.count == 1, links.downloads.isEmpty {
                pikpak.openShare(links.shares[0])
                dismiss()
                return
            }
            if !links.shares.isEmpty {
                for share in links.shares.reversed() { ShareLinks.shared.add(share) }
                message = [message, "Đã thêm \(links.shares.count) link vào mục Link chia sẻ."].compactMap { $0 }.joined(separator: " ")
            }
            if let fresh = try? await pikpak.offlineTasks() { tasks = fresh }
        }
    }

    private func work(_ job: @escaping @MainActor () async throws -> Void) {
        busy = true
        message = nil
        Task {
            do { try await job() } catch { message = errorText(error) }
            busy = false
        }
    }

    // MARK: - PikPak đang tải gì

    @ViewBuilder private var taskList: some View {
        if let tasks, !tasks.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("PikPak tải gần đây").font(.headline)
                ForEach(tasks.prefix(15)) { task in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(task.name).font(.subheadline).lineLimit(2).truncationMode(.middle)
                        Text(status(task))
                            .font(.footnote)
                            .foregroundStyle(task.isFailed ? Palette.tabActive : Palette.textMuted)
                        if !task.isDone && !task.isFailed {
                            ProgressView(value: Double(min(100, max(0, task.progress))), total: 100).tint(Palette.accent)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
        }
    }

    private func status(_ task: PikPakTask) -> String {
        if task.isDone { return "Đã về kho" + (task.size > 0 ? " · " + PikPakFile.sizeText(task.size) : "") }
        if task.isFailed { return "Lỗi" + (task.message.isEmpty ? "" : ": " + task.message) }
        return "Đang tải \(task.progress)%"
    }
}
