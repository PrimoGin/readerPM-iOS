import SwiftUI

/// Chỗ để đi tới trong tab Telegram.
struct TelegramPlace: Hashable, Identifiable {
    enum Tab: String, CaseIterable, Identifiable {
        case chat = "Chat", video = "Phim", photo = "Ảnh", file = "File"
        var id: String { rawValue }
    }

    var chat: Int64?
    var topic: Int64?
    var title: String
    /// Có giá trị khi tìm trong mọi chat.
    var query = ""
    /// Mở chat rồi nhảy tới tin này.
    var message: Int64 = 0
    /// Nhóm chia chủ đề: xem trộn mọi chủ đề, không hỏi chọn chủ đề nào.
    var whole = false
    var tab = Tab.chat
    var isStore = false

    var id: Self { self }
}

/// Đi tới một chỗ khác trong Telegram từ nơi không đặt được `NavigationLink` (menu, link trong tin).
private struct TelegramGoKey: EnvironmentKey {
    static let defaultValue: @MainActor (TelegramPlace) -> Void = { _ in }
}

extension EnvironmentValues {
    var goTelegram: @MainActor (TelegramPlace) -> Void {
        get { self[TelegramGoKey.self] }
        set { self[TelegramGoKey.self] = newValue }
    }
}

/// Tab Telegram của Thư viện: đăng nhập, rồi danh sách chat.
struct TelegramHome: View {
    private enum Kind: String, CaseIterable, Identifiable {
        case all = "Tất cả", channel = "Kênh", group = "Nhóm", person = "Riêng"
        var id: String { rawValue }

        func fits(_ chat: TelegramChat) -> Bool {
            switch self {
            case .all: return true
            case .channel: return chat.kind == .channel
            case .group: return chat.kind == .group
            case .person: return chat.kind == .person
            }
        }
    }

    @State private var search = ""
    @State private var kind = Kind.all
    @State private var error: String?
    @Environment(\.goTelegram) private var go

    private var telegram: TelegramModel { .shared }

    var body: some View {
        Group {
            switch telegram.stage {
            case .ready: chats
            case .starting:
                VStack(spacing: 14) {
                    ProgressView()
                    Text(telegram.connection.isEmpty ? "Đang mở Telegram" : telegram.connection).foregroundStyle(Palette.textMuted)
                    if !telegram.connection.isEmpty { proxyLink }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 70)
            default: TelegramLogin(stage: telegram.stage)
            }
        }
        .onAppear { telegram.open() }
    }

    private var proxyLink: some View {
        NavigationLink { TelegramSettings() } label: {
            Text("Mạng chặn Telegram? Thêm proxy").foregroundStyle(Palette.tabActive).frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }

    private var chats: some View {
        let words = SearchIndex.fold(search.trimmingCharacters(in: .whitespaces))
        let shown = telegram.chats.filter { kind.fits($0) && (words.isEmpty || SearchIndex.fold(telegram.title($0)).contains(words)) }
        return VStack(alignment: .leading, spacing: 14) {
            TextField("", text: $search, prompt: Text("Tìm chat hoặc phim").foregroundStyle(Palette.textMuted))
                .submitLabel(.search)
                .modifier(FieldBox())
            if words.isEmpty {
                HStack(spacing: 10) {
                    NavigationLink(value: TelegramPlace(title: "Kho file", isStore: true)) { shortcut("Kho file", "tray.full") }
                    Button {
                        Task {
                            do {
                                let chat = try await telegram.savedChat()
                                go(TelegramPlace(chat: chat.id, title: telegram.title(chat)))
                            } catch { self.error = errorText(error) }
                        }
                    } label: { shortcut("Tin đã lưu", "bookmark") }
                }
                .buttonStyle(.plain)
            }
            TelegramChips(all: Kind.allCases, picked: $kind)
            if let error { Text(error).font(.footnote).foregroundStyle(Palette.tabActive) }
            if !telegram.connection.isEmpty {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(telegram.connection).font(.footnote).foregroundStyle(Palette.textMuted)
                }
            }
            if !words.isEmpty {
                NavigationLink(value: TelegramPlace(title: "“\(search)”", query: search)) {
                    Label("Tìm phim “\(search)” trong mọi chat", systemImage: "magnifyingglass")
                        .foregroundStyle(Palette.tabActive)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if shown.isEmpty {
                Text(words.isEmpty ? "Chưa có chat nào" : "Không có chat nào tên như vậy")
                    .foregroundStyle(Palette.textMuted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 30)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(shown) { chat in
                        NavigationLink(value: TelegramPlace(chat: chat.id, title: telegram.title(chat))) { row(chat) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Mở phần Phim và File", systemImage: "play.rectangle") {
                                    go(TelegramPlace(chat: chat.id, title: telegram.title(chat), whole: true, tab: .video))
                                }
                                if chat.unread > 0 {
                                    Button("Đánh dấu đã đọc", systemImage: "checkmark.circle") { Task { await telegram.markRead(chat) } }
                                }
                            }
                        if chat.id != shown.last?.id { Divider().overlay(Palette.border) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
                if words.isEmpty && telegram.chats.count >= 90 {
                    Button("Tải thêm chat") { Task { await telegram.loadChats() } }
                        .foregroundStyle(Palette.tabActive)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
    }

    private func shortcut(_ name: String, _ icon: String) -> some View {
        Label(name, systemImage: icon)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Palette.text)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
    }

    private func when(_ date: Double) -> String {
        guard date > 0 else { return "" }
        let day = Date(timeIntervalSince1970: date)
        return Calendar.current.isDateInToday(day) ? day.formatted(date: .omitted, time: .shortened) : day.formatted(.dateTime.day().month(.twoDigits))
    }

    private func row(_ chat: TelegramChat) -> some View {
        HStack(spacing: 14) {
            TelegramPicture(file: chat.photo, mini: chat.mini) {
                if telegram.isSaved(chat) { Image(systemName: "bookmark.fill") } else { Text(chat.title.prefix(1).uppercased()).font(.headline) }
            }
            .frame(width: 48, height: 48)
            .secret(12)
            .clipShape(Circle())
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if chat.isPinned { Image(systemName: "pin.fill").font(.caption2).foregroundStyle(Palette.accent2).accessibilityLabel("Đã ghim") }
                    Text(telegram.title(chat)).lineLimit(1).secret()
                }
                Text((chat.kind == .channel ? "Kênh" : chat.kind == .group ? "Nhóm" : "Chat riêng") + (chat.preview.isEmpty ? "" : " · " + chat.preview))
                    .font(.footnote)
                    .foregroundStyle(Palette.textMuted)
                    .lineLimit(1)
                    .secret()
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 5) {
                Text(when(chat.date)).font(.caption).foregroundStyle(Palette.textMuted)
                TelegramBadge(count: chat.unread)
            }
        }
        .foregroundStyle(Palette.text)
        .frame(minHeight: 66)
        .contentShape(Rectangle())
    }
}

/// Ảnh lấy từ Telegram: bản mờ gửi kèm hiện trước, bản rõ hiện sau.
struct TelegramPicture<Empty: View>: View {
    let file: Int32
    let mini: Data?
    var back = Palette.thumb
    @ViewBuilder let empty: () -> Empty

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            back
            if let shown = image ?? mini.flatMap({ UIImage(data: $0) }) {
                Color.clear.overlay { Image(uiImage: shown).resizable().scaledToFill() }.clipped()
            } else {
                empty()
            }
        }
        .task(id: file) { image = await TelegramModel.shared.picture(file) }
    }
}

// MARK: - Phim, file, ảnh của một chat

struct TelegramMediaScreen: View {
    let place: TelegramPlace
    /// Nằm trong màn chat: chỉ một loại, không có nút chọn loại.
    let only: TelegramModel.Filter?

    @Environment(Playback.self) private var playback
    @Environment(DownloadManager.self) private var downloads
    @State private var picked = TelegramModel.Filter.video
    @State private var query = ""
    @State private var items: [TelegramMedia] = []
    @State private var next = ""
    @State private var loading = false
    @State private var error: String?
    @State private var picture: TelegramMedia?
    @State private var added: String?

    private var telegram: TelegramModel { .shared }
    private var filter: TelegramModel.Filter { only ?? picked }

    /// Đổi một trong các thứ này là tìm lại từ đầu.
    private struct Ask: Equatable { let filter: TelegramModel.Filter, query: String }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if only == nil {
                    Picker("Loại", selection: $picked) {
                        ForEach(TelegramModel.Filter.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                if place.query.isEmpty {
                    TextField("", text: $query, prompt: Text("Tìm trong chat này").foregroundStyle(Palette.textMuted))
                        .submitLabel(.search)
                        .modifier(FieldBox())
                }
                if let error {
                    Text(error).font(.subheadline).foregroundStyle(Palette.tabActive)
                    Button("Thử lại") { Task { await more() } }.frame(minHeight: 44).foregroundStyle(Palette.tabActive)
                } else if items.isEmpty && !loading {
                    Text(filter == .video ? "Không thấy phim nào. Phim gửi dạng file nằm ở mục File." : "Không thấy gì.")
                        .foregroundStyle(Palette.textMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 30)
                }
                if filter == .photo { photos } else if !items.isEmpty { list }
                if loading { ProgressView().frame(maxWidth: .infinity).padding(.vertical, 20) }
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle(place.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.background, for: .navigationBar)
        .overlay(alignment: .bottom) {
            if let added {
                Text(added).font(.subheadline).padding(.horizontal, 18).padding(.vertical, 12)
                    .background(Palette.surfaceRaised, in: Capsule())
                    .padding(.bottom, 14)
                    .task(id: added) {
                        try? await Task.sleep(for: .seconds(2.5))
                        if !Task.isCancelled { self.added = nil }
                    }
            }
        }
        .sheet(item: $picture) { TelegramPhoto(photo: $0) }
        .task(id: Ask(filter: filter, query: query)) {
            if !query.isEmpty { try? await Task.sleep(for: .milliseconds(450)) }
            guard !Task.isCancelled else { return }
            items = []
            next = ""
            await more(fresh: true)
        }
    }

    private var list: some View {
        LazyVStack(spacing: 0) {
            ForEach(items) { item in
                HStack(spacing: 0) {
                    Button { open(item) } label: { row(item) }.buttonStyle(.plain)
                    if item.canSave {
                        Button { save(item) } label: {
                            Image(systemName: "arrow.down.to.line").frame(width: 44, height: 60).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.textMuted)
                        .accessibilityLabel("Tải \(item.title) về máy")
                    }
                }
                .onAppear { if item.id == items.last?.id { Task { await more() } } }
                if item.id != items.last?.id { Divider().overlay(Palette.border) }
            }
        }
        .padding(.leading, 14)
        .padding(.vertical, 4)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
    }

    private var photos: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: 4) {
            ForEach(items) { item in
                Button { picture = item } label: {
                    TelegramPicture(file: item.thumb, mini: item.mini) { Image(systemName: "photo") }
                        .aspectRatio(1, contentMode: .fit)
                        .secret(16)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ảnh \(item.title)")
                .onAppear { if item.id == items.last?.id { Task { await more() } } }
            }
        }
    }

    private func row(_ item: TelegramMedia) -> some View {
        HStack(spacing: 14) {
            TelegramPicture(file: item.thumb, mini: item.mini) {
                Image(systemName: item.kind == .video ? "play.rectangle" : "doc").font(.title3)
            }
            .frame(width: 92, height: 60)
            .secret(12)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).lineLimit(2).secret()
                Text(item.detail).font(.footnote).foregroundStyle(Palette.textMuted)
                if let progress = playback.history.entries["telegram:" + item.id]?.progress { ProgressView(value: progress).tint(Palette.accent) }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Palette.text)
        .padding(.vertical, 8)
        .frame(minHeight: 76)
        .contentShape(Rectangle())
    }

    private func open(_ item: TelegramMedia) {
        switch item.kind {
        case .video: playback.play(LibraryEntry(item).playItem, folder: items.map { LibraryEntry($0) })
        case .photo: picture = item
        case .file: if item.canSave { save(item) } else { added = "Kênh này không cho lưu nội dung." }
        }
    }

    private func save(_ item: TelegramMedia) {
        downloads.add(LibraryEntry(item))
        added = "Đã thêm vào tab Tải về."
    }

    private func more(fresh: Bool = false) async {
        guard !loading || fresh, fresh || !next.isEmpty || error != nil else { return }
        let ask = Ask(filter: filter, query: query)
        loading = true
        error = nil
        defer { if ask == Ask(filter: filter, query: query) { loading = false } }
        do {
            // Trang trống nhưng còn tiếp thì xem luôn trang sau, tối đa vài trang.
            for _ in 0..<5 {
                let got = try await telegram.find(place.query.isEmpty ? query : place.query, chat: place.chat, topic: place.topic, filter: filter, after: next)
                guard !Task.isCancelled, ask == Ask(filter: filter, query: query) else { return }
                let had = Set(items.map(\.id))
                let new = got.items.filter { !had.contains($0.id) }
                items += new
                next = got.next
                if !new.isEmpty || next.isEmpty { break }
            }
        } catch {
            guard ask == Ask(filter: filter, query: query) else { return }
            self.error = errorText(error)
        }
    }
}

struct TelegramPhoto: View {
    let photo: TelegramMedia
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let image { Image(uiImage: image).resizable().scaledToFit() } else { ProgressView() }
            }
            .task { image = await TelegramModel.shared.picture(photo.file) }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } }
                if let image, photo.canSave {
                    ToolbarItem(placement: .topBarLeading) {
                        ShareLink(item: Image(uiImage: image), preview: SharePreview(photo.title, image: Image(uiImage: image)))
                    }
                }
            }
        }
        .tint(Palette.tabActive)
    }
}

// MARK: - Đăng nhập

private struct TelegramLogin: View {
    let stage: TelegramModel.Stage

    @State private var first = ""
    @State private var second = ""
    @State private var busy = false
    @State private var error: String?

    private var telegram: TelegramModel { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            switch stage {
            case .needsKeys:
                head("Kết nối Telegram", "Telegram đòi mỗi app một API ID riêng. Anh vào my.telegram.org, mục API development tools, rồi dán hai dòng vào đây. Chúng chỉ nằm trong Keychain của iPhone này.")
                field("API ID (dãy số)", $first, "1234567").keyboardType(.numberPad)
                secret("API hash (32 ký tự)", $second)
                button("Lưu và tiếp tục", ready: !first.isEmpty && !second.isEmpty) { try telegram.setKeys(id: first, hash: second) }
                if let link = URL(string: "https://my.telegram.org") {
                    Link("Mở my.telegram.org", destination: link).foregroundStyle(Palette.tabActive).frame(minHeight: 44)
                }
            case .phone:
                head("Đăng nhập Telegram", "Số điện thoại của tài khoản Telegram.")
                field("Số điện thoại", $first, "0912 345 678").keyboardType(.phonePad).textContentType(.telephoneNumber)
                button("Gửi mã", ready: first.count >= 8) { try await telegram.sendPhone(first) }
                more
            case let .code(note):
                head("Nhập mã xác nhận", note)
                field("Mã", $first, "12345").keyboardType(.numberPad).textContentType(.oneTimeCode)
                button("Tiếp tục", ready: first.count >= 4) { try await telegram.sendCode(first) }
                Button("Gửi lại mã") { run { try await telegram.resendCode() } }.foregroundStyle(Palette.tabActive).frame(minHeight: 44)
                more
            case let .password(hint):
                head("Mật khẩu 2 lớp", "Tài khoản có bật xác minh 2 bước." + (hint.isEmpty ? "" : " Gợi ý: " + hint))
                secret("Mật khẩu 2 lớp", $first)
                button("Đăng nhập", ready: !first.isEmpty) { try await telegram.sendPassword(first) }
                more
            case let .stuck(note):
                head("Cần app Telegram chính thức", note)
                more
            case .starting, .ready: EmptyView()
            }
            if let text = error ?? telegram.startError { Text(text).font(.subheadline).foregroundStyle(Palette.tabActive) }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.text)
        .padding(20)
        .onChange(of: stage) {
            first = ""
            second = ""
            error = nil
        }
    }

    private var more: some View {
        NavigationLink("Đổi API ID hoặc thêm proxy") { TelegramSettings() }.foregroundStyle(Palette.tabActive).frame(minHeight: 44)
    }

    private func head(_ title: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.title2.bold())
            Text(note).font(.subheadline).foregroundStyle(Palette.textMuted)
        }
    }

    private func field(_ name: String, _ text: Binding<String>, _ example: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name).font(.footnote.weight(.semibold))
            TextField("", text: text, prompt: Text(verbatim: example).foregroundStyle(Palette.textMuted)).modifier(FieldBox())
        }
    }

    private func secret(_ name: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name).font(.footnote.weight(.semibold))
            SecureField("", text: text).modifier(FieldBox())
        }
    }

    private func button(_ text: String, ready: Bool, action: @escaping () async throws -> Void) -> some View {
        Button { run(action) } label: {
            HStack(spacing: 10) {
                if busy { ProgressView().tint(.white) }
                Text(text).font(.body.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Palette.accentButton, in: RoundedRectangle(cornerRadius: 14))
            .foregroundStyle(.white)
        }
        .disabled(busy || !ready)
        .opacity(ready ? 1 : 0.5)
    }

    private func run(_ action: @escaping () async throws -> Void) {
        guard !busy else { return }
        busy = true
        error = nil
        Task {
            do { try await action() } catch { self.error = errorText(error) }
            busy = false
        }
    }
}

// MARK: - Cài đặt

struct TelegramSettings: View {
    @State private var used: Int64?
    @State private var proxy = ""
    @State private var note: String?
    @State private var asks: Ask?

    private enum Ask: String, Identifiable {
        case logout = "Đăng xuất Telegram?", keys = "Đổi API ID?", clean = "Dọn file Telegram?"
        var id: String { rawValue }
    }

    private var telegram: TelegramModel { .shared }

    var body: some View {
        List {
            Group {
                Section("Tài khoản") {
                    if telegram.stage == .ready {
                        Text(telegram.name.isEmpty ? "Đã đăng nhập" : telegram.name)
                        Button("Đăng xuất") { asks = .logout }
                    } else {
                        Text("Chưa đăng nhập. Anh vào tab Thư viện → Telegram.").foregroundStyle(Palette.textMuted)
                    }
                    if telegram.stage != .needsKeys { Button("Đổi API ID và API hash") { asks = .keys } }
                }
                Section {
                    HStack {
                        Text("File xem tạm trên máy")
                        Spacer()
                        Text(used.map(PikPakFile.sizeText) ?? "…").font(.subheadline.monospacedDigit()).foregroundStyle(Palette.textMuted)
                    }
                    Button("Dọn") { asks = .clean }.disabled((used ?? 0) == 0)
                } footer: { Text("Xem phim Telegram là tải dần về máy. App tự giữ khoảng 2 GB, phim cũ nhất đi trước.") }
                Section {
                    if telegram.hasProxy {
                        Button("Bỏ proxy đang dùng") { Task { await telegram.dropProxies() } }
                    }
                    TextField("Dán link t.me/proxy?…", text: $proxy)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Dùng proxy này") {
                        Task {
                            do {
                                try await telegram.useProxy(proxy)
                                proxy = ""
                                note = "Đã bật proxy."
                            } catch { note = errorText(error) }
                        }
                    }
                    .disabled(proxy.isEmpty || telegram.stage == .needsKeys)
                    if let note { Text(note).font(.footnote).foregroundStyle(Palette.tabActive) }
                } header: { Text("Proxy") } footer: { Text("Chỉ cần khi nhà mạng chặn Telegram mà anh không bật VPN.") }
            }
            .listRowBackground(Palette.surface)
            .listRowSeparatorTint(Palette.border)
        }
        .tint(Palette.tabActive)
        .foregroundStyle(Palette.text)
        .scrollContentBackground(.hidden)
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("Telegram")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            telegram.open()
            await measure()
        }
        .confirmationDialog(asks?.rawValue ?? "", isPresented: Binding(get: { asks != nil }, set: { if !$0 { asks = nil } }),
                            titleVisibility: .visible, presenting: asks) { ask in
            Button(ask == .clean ? "Dọn" : ask == .keys ? "Đổi" : "Đăng xuất", role: .destructive) {
                Task {
                    switch ask {
                    case .logout: await telegram.logOut()
                    case .keys: await telegram.forgetKeys()
                    case .clean:
                        telegram.clean(keeping: 0)
                        try? await Task.sleep(for: .seconds(1.5))
                    }
                    await measure()
                }
            }
            Button("Huỷ", role: .cancel) {}
        } message: { ask in
            switch ask {
            case .logout: Text("Phiên đăng nhập trên iPhone này sẽ bị xoá.")
            case .keys: Text("App sẽ đăng xuất Telegram và hỏi lại API ID, API hash.")
            case .clean: Text("Phim đã tải về thư mục readerPM vẫn giữ.")
            }
        }
    }

    private func measure() async { if telegram.stage == .ready { used = await telegram.storage() } else { used = 0 } }
}
