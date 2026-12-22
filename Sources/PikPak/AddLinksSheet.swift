import SwiftUI

/// Nút "+": dán link chia sẻ PikPak để lưu vào kho, hoặc link thường/magnet để PikPak tự tải.
struct AddLinksSheet: View {
    /// Link điền sẵn (bấm từ trình duyệt).
    var initial = ""
    /// Gọi khi đóng mà trong kho có thể đã có thêm phim.
    let onAdded: () -> Void

    private struct OpenShare: Identifiable {
        let share: PikPakShare
        let content: PikPakShareContent
        var picked: Set<String>
        var saved = false
        var id: String { share.id }
    }

    @Environment(PikPakModel.self) private var pikpak
    @Environment(NasModel.self) private var nas
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var busy = false
    @State private var message: String?
    @State private var shares: [OpenShare] = []
    @State private var locked: PikPakShare?
    @State private var passCode = ""
    @State private var tasks: [PikPakTask]?
    @State private var added = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    input
                    ForEach($shares) { $item in shareCard($item) }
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
        .alert("Link này cần mật khẩu", isPresented: Binding(get: { locked != nil }, set: { if !$0 { locked = nil } })) {
            TextField("Mật khẩu chia sẻ", text: $passCode)
            Button("Mở") { unlock() }
            Button("Huỷ", role: .cancel) {}
        }
        .task {
            while !Task.isCancelled {
                do { tasks = try await pikpak.offlineTasks() } catch is PikPakError {
                    return // PikPak từ chối (chưa xác minh...): đừng hỏi dồn
                } catch {}
                try? await Task.sleep(for: .seconds(6))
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
            Text("Dán link chia sẻ PikPak, link tải hoặc magnet. PikPak tự tải về kho, iPhone không phải tải.")
                .font(.subheadline)
                .foregroundStyle(Palette.textMuted)
            TextField("", text: $text, prompt: Text("Mỗi dòng một link").foregroundStyle(Palette.textMuted), axis: .vertical)
                .lineLimit(2...6)
                .keyboardType(.URL)
                .padding(.vertical, 12)
                .modifier(FieldBox())
            HStack(spacing: 10) {
                PasteButton(payloadType: String.self) { parts in
                    let pasted = parts.joined(separator: "\n")
                    Task { @MainActor in text = text.isEmpty ? pasted : text + "\n" + pasted }
                }
                .tint(Palette.surfaceRaised)
                Button(action: submit) {
                    HStack(spacing: 10) {
                        if busy { ProgressView().tint(.white) }
                        Text("Thêm").font(.body.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Palette.accentButton, in: RoundedRectangle(cornerRadius: 14))
                    .foregroundStyle(.white)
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
                                text = text.replacingOccurrences(of: magnet, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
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
                text = text.replacingOccurrences(of: link, with: "")
            }
            for share in links.shares { try await open(share) }
            text = ""
            if let fresh = try? await pikpak.offlineTasks() { tasks = fresh }
        }
    }

    private func open(_ share: PikPakShare) async throws {
        do {
            let content = try await pikpak.open(share)
            shares.removeAll { $0.id == share.id }
            shares.append(OpenShare(share: share, content: content, picked: Set(content.files.map(\.id))))
        } catch let PikPakError.needPassCode(wrong) {
            if wrong { message = "Sai mật khẩu chia sẻ, anh nhập lại nhé." }
            passCode = ""
            locked = share
        }
    }

    private func unlock() {
        guard var share = locked else { return }
        locked = nil
        share.passCode = passCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !share.passCode.isEmpty else { return }
        work { [share] in try await open(share) }
    }

    private func work(_ job: @escaping @MainActor () async throws -> Void) {
        busy = true
        message = nil
        Task {
            do { try await job() } catch { message = errorText(error) }
            busy = false
        }
    }

    // MARK: - Link chia sẻ

    private func shareCard(_ item: Binding<OpenShare>) -> some View {
        let share = item.wrappedValue
        return VStack(alignment: .leading, spacing: 8) {
            Text("Trong link chia sẻ").font(.headline)
            if share.content.files.isEmpty {
                Text("Link này trống.").foregroundStyle(Palette.textMuted)
            }
            LazyVStack(spacing: 0) {
                ForEach(share.content.files) { file in
                    let on = share.picked.contains(file.id)
                    Button {
                        item.wrappedValue.picked.formSymmetricDifference([file.id])
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(on ? Palette.accent : Palette.textMuted)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(file.name).lineLimit(2).truncationMode(.middle)
                                Text(file.detail).font(.footnote).foregroundStyle(Palette.textMuted)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .disabled(share.saved)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            if share.saved {
                Text("Đã nhờ PikPak lưu. Ít phút nữa phim nằm trong thư mục “Pack From Shared”.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.textMuted)
            } else if !share.content.files.isEmpty {
                Button {
                    work {
                        try await pikpak.save(share.share, token: share.content.token, fileIds: Array(share.picked))
                        added = true
                        item.wrappedValue.saved = true
                    }
                } label: {
                    Text("Lưu \(share.picked.count) mục vào kho")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Palette.accentButton, in: RoundedRectangle(cornerRadius: 14))
                        .foregroundStyle(.white)
                }
                .disabled(busy || share.picked.isEmpty)
            }
        }
        .padding(16)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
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
