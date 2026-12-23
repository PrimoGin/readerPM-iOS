import SwiftUI

struct ShareListRoute: Hashable {}

/// Dòng "Link chia sẻ" ở đầu kho PikPak, chỉ hiện khi đã từng mở link nào.
struct ShareLinksRow: View {
    var body: some View {
        let links = ShareLinks.shared
        if !links.links.isEmpty || !links.copies.isEmpty {
            NavigationLink(value: ShareListRoute()) {
                HStack(spacing: 14) {
                    Image(systemName: "link").font(.system(size: 20)).foregroundStyle(Palette.accent2).frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Link chia sẻ")
                        Text(["\(links.links.count) link đã mở", links.copies.isEmpty ? "" : "\(links.copies.count) bản lưu tạm"].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.footnote)
                            .foregroundStyle(Palette.textMuted)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.textMuted)
                }
                .foregroundStyle(Palette.text)
                .padding(.horizontal, 16)
                .frame(minHeight: 64)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.top, 18)
        }
    }
}

/// Các link chia sẻ đã mở và các bản "Lưu rồi phát" còn trong kho.
struct ShareListScreen: View {
    @Environment(PikPakModel.self) private var pikpak
    @State private var renaming: ShareLinks.Link?
    @State private var title = ""
    @State private var deleting = false
    @State private var note: String?

    private var store: ShareLinks { .shared }

    var body: some View {
        List {
            Section {
                ForEach(store.links) { link in
                    NavigationLink(value: FolderPlace(folder: .share(id: link.id, parent: ""), name: link.name)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(link.name).lineLimit(2).truncationMode(.middle).secret()
                            Text("mypikpak.com/s/" + link.id).font(.footnote).foregroundStyle(Palette.textMuted).lineLimit(1)
                        }
                    }
                    .swipeActions { Button("Bỏ", role: .destructive) { store.remove(link.id) } }
                    .contextMenu {
                        Button("Đổi tên", systemImage: "pencil") { title = link.title; renaming = link }
                        Button("Sao chép link", systemImage: "doc.on.doc") {
                            UIPasteboard.general.string = link.address + (link.pass.isEmpty ? "" : "  (mật khẩu: \(link.pass))")
                            note = "Đã sao chép link."
                        }
                        Button("Bỏ khỏi danh sách", systemImage: "trash", role: .destructive) { store.remove(link.id) }
                    }
                }
                if store.links.isEmpty { Text("Chưa có link nào.").foregroundStyle(Palette.textMuted) }
            } header: { Text("Link đã mở") } footer: { Text(note ?? "Bỏ khỏi danh sách không xoá phim nào.").foregroundStyle(Palette.textMuted) }
            .listRowBackground(Palette.surface)
            .listRowSeparatorTint(Palette.border)
            if !store.copies.isEmpty {
                Section {
                    ForEach(store.copies) { copy in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(copy.name).lineLimit(2).truncationMode(.middle).secret()
                            Text(PikPakFile.sizeText(copy.size)).font(.footnote).foregroundStyle(Palette.textMuted)
                        }
                        .swipeActions { Button("Giữ hẳn") { store.removeCopies([copy.id]) } }
                    }
                    Button("Xoá hết khỏi kho", role: .destructive) { deleting = true }.foregroundStyle(Palette.tabActive)
                } header: { Text("Bản lưu tạm trong kho") } footer: { Text("Phim app chép vào kho lúc anh bấm Lưu rồi phát. Vuốt rồi chọn Giữ hẳn nếu muốn giữ phim đó.").foregroundStyle(Palette.textMuted) }
                .listRowBackground(Palette.surface)
                .listRowSeparatorTint(Palette.border)
            }
        }
        .scrollContentBackground(.hidden)
        .foregroundStyle(Palette.text)
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("Link chia sẻ")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.background, for: .navigationBar)
        .alert("Đổi tên link", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }), presenting: renaming) { link in
            TextField("Tên", text: $title)
            Button("Lưu") { store.rename(link.id, to: title.trimmingCharacters(in: .whitespacesAndNewlines)) }
            Button("Huỷ", role: .cancel) {}
        }
        .confirmationDialog("Xoá hẳn \(store.copies.count) bản lưu tạm khỏi kho PikPak?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Xoá hết", role: .destructive) {
                let ids = store.copies.map(\.id)
                Task {
                    do { try await pikpak.deleteCopies(ids) } catch { note = "Chưa xoá được: " + (errorText(error) ?? "") }
                }
            }
            Button("Huỷ", role: .cancel) {}
        } message: { Text("Không qua thùng rác, trả lại " + PikPakFile.sizeText(store.copies.reduce(0) { $0 + $1.size }) + ".") }
    }
}

/// Phần riêng của thư mục nằm trong link chia sẻ: hỏi mật khẩu, lưu vào kho, lưu rồi phát, xem xong hỏi xoá.
@MainActor
@Observable
final class ShareActions {
    /// Đang chờ PikPak chép.
    private(set) var busy: String?
    var note: String?
    /// Chờ anh đồng ý lưu rồi phát.
    var asking: LibraryEntry?
    /// Bản chép đang phát; đóng trình phát thì hỏi xoá.
    private(set) var playing: ShareLinks.Copy?
    var deleting: ShareLinks.Copy?

    @ObservationIgnored private var job: Task<Void, Never>?

    func save(_ files: [LibraryEntry], share: String, _ pikpak: PikPakModel) {
        let ids = files.map(\.playItem.fileId)
        start("Đang nhờ PikPak lưu") {
            try await pikpak.save(share: share, files: ids)
            self.note = "Đã nhờ PikPak lưu \(ids.count) mục. Ít phút nữa có trong thư mục “Pack From Shared”."
        }
    }

    func saveAndPlay(_ file: LibraryEntry, share: String, _ pikpak: PikPakModel, _ playback: Playback) {
        start("Đang lưu vào kho rồi mở phim") {
            let (copy, isNew) = try await pikpak.copy(share: share, file: file)
            let mine = ShareLinks.Copy(id: copy.id, name: copy.name.isEmpty ? file.name : copy.name, size: copy.size)
            if isNew { ShareLinks.shared.add(mine) }
            // Bấm Thôi lúc PikPak vừa chép xong: không mở phim, bản chép vẫn nằm trong danh sách để xoá.
            try Task.checkCancellation()
            if isNew { self.playing = mine } else { self.note = "Phim này đã có sẵn trong kho, app phát bản đó và sẽ không xoá." }
            playback.play(PlayItem(source: .pikPak, fileId: copy.id, folderId: copy.parentId, name: mine.name), folder: [])
        }
    }

    /// Trình phát vừa đóng.
    func closed() {
        guard let playing else { return }
        self.playing = nil
        deleting = playing
    }

    func delete(_ copy: ShareLinks.Copy, _ pikpak: PikPakModel) {
        start("Đang xoá bản lưu tạm") {
            try await pikpak.deleteCopies([copy.id])
            self.note = "Đã xoá, trả lại " + PikPakFile.sizeText(copy.size) + "."
        }
    }

    func cancel() { job?.cancel() }

    private func start(_ what: String, _ work: @escaping @MainActor () async throws -> Void) {
        guard busy == nil else { return }
        busy = what
        note = nil
        job = Task {
            do { try await work() } catch { note = errorText(error) }
            busy = nil
        }
    }
}

/// Lời nhắc và các hộp thoại của thư mục trong link chia sẻ, đặt trên `FolderContent`.
struct SharePanel: View {
    let share: String
    let actions: ShareActions
    /// Ở lớp ngoài cùng của link.
    let isRoot: Bool

    @Environment(PikPakModel.self) private var pikpak
    @Environment(Playback.self) private var playback

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let busy = actions.busy {
                HStack(spacing: 12) {
                    ProgressView()
                    Text(busy).font(.subheadline)
                    Spacer(minLength: 0)
                    Button("Thôi") { actions.cancel() }.frame(minHeight: 44)
                }
            } else if let note = actions.note {
                Text(note).font(.subheadline)
            } else if isRoot {
                Text("Xem thẳng từ link, không lưu vào kho. PikPak có thể chỉ cho xem đoạn đầu của phim chưa lưu; nếu bị ngắt, giữ vào phim rồi chọn Lưu rồi phát.")
                    .font(.footnote)
                    .foregroundStyle(Palette.textMuted)
            }
        }
        .foregroundStyle(Palette.text)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .onChange(of: playback.current == nil) { _, closed in if closed { actions.closed() } }
        .confirmationDialog("Lưu “\(actions.asking?.name ?? "")” vào kho rồi phát?", isPresented: bind(\.asking), titleVisibility: .visible, presenting: actions.asking) { file in
            Button("Lưu và phát") { actions.saveAndPlay(file, share: share, pikpak, playback) }
            Button("Huỷ", role: .cancel) {}
        } message: { file in
            Text("Cần \(PikPakFile.sizeText(file.size)) trống trong kho PikPak. Xem xong app hỏi có xoá không.")
        }
        .confirmationDialog("Xoá bản đã lưu tạm?", isPresented: bind(\.deleting), titleVisibility: .visible, presenting: actions.deleting) { copy in
            Button("Xoá khỏi kho", role: .destructive) { actions.delete(copy, pikpak) }
            Button("Giữ lại", role: .cancel) {}
        } message: { copy in
            Text("“\(copy.name)” (\(PikPakFile.sizeText(copy.size))) đang nằm trong kho. Xoá là xoá hẳn, không qua thùng rác. Giữ lại thì xoá sau ở mục Link chia sẻ.")
        }
    }

    private func bind<T>(_ key: ReferenceWritableKeyPath<ShareActions, T?>) -> Binding<Bool> {
        Binding(get: { actions[keyPath: key] != nil }, set: { if !$0 { actions[keyPath: key] = nil } })
    }
}
