import PhotosUI
import QuickLook
import SwiftUI

/// Mọi nơi đi tới trong Telegram đều qua đây: chọn màn theo loại chat.
struct TelegramScreen: View {
    let place: TelegramPlace

    var body: some View {
        if place.isStore {
            TelegramStore()
        } else if !place.query.isEmpty {
            TelegramMediaScreen(place: place, only: nil)
        } else if place.topic == nil, !place.whole, let id = place.chat, let chat = TelegramModel.shared.chat(id), TelegramModel.shared.isForum(chat) {
            TelegramTopics(chat: chat)
        } else {
            TelegramChatScreen(place: place)
        }
    }
}

/// Nhóm chia chủ đề: hiện danh sách chủ đề trước, có dòng "Tất cả" như bản Android.
private struct TelegramTopics: View {
    let chat: TelegramChat
    @State private var topics: [TelegramModel.Topic] = []
    @State private var error: String?
    @State private var loaded = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                NavigationLink(value: TelegramPlace(chat: chat.id, title: chat.title, whole: true)) {
                    row("Tất cả", "Tin của mọi chủ đề trộn chung", icon: "list.bullet", unread: TelegramModel.shared.chat(chat.id)?.unread ?? 0)
                }
                ForEach(topics) { topic in
                    Divider().overlay(Palette.border)
                    NavigationLink(value: TelegramPlace(chat: chat.id, topic: topic.id, title: topic.name)) {
                        row(topic.name, (topic.isClosed ? "Đã đóng · " : "") + topic.preview, icon: topic.isPinned ? "pin.fill" : "number", unread: topic.unread)
                    }
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
            .padding(16)
            if let error { Text(error).font(.subheadline).foregroundStyle(Palette.tabActive).padding(.horizontal, 20) }
            if !loaded { ProgressView().padding(20) }
        }
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle(chat.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.background, for: .navigationBar)
        .task {
            do { topics = try await TelegramModel.shared.topics(of: chat.id) } catch { self.error = errorText(error) }
            loaded = true
        }
    }

    private func row(_ title: String, _ note: String, icon: String, unread: Int) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).foregroundStyle(Palette.accent2).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).lineLimit(1).secret()
                if !note.isEmpty { Text(note).font(.footnote).foregroundStyle(Palette.textMuted).lineLimit(1).secret() }
            }
            Spacer(minLength: 0)
            TelegramBadge(count: unread)
        }
        .foregroundStyle(Palette.text)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
    }
}

struct TelegramBadge: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Text(count > 999 ? "999+" : "\(count)")
                .font(.caption.weight(.semibold).monospacedDigit())
                .padding(.horizontal, 8)
                .frame(minWidth: 24, minHeight: 24)
                .accentPlate(in: Capsule())
                .accessibilityLabel("\(count) tin chưa đọc")
        }
    }
}

// MARK: - Một chat

struct TelegramChatScreen: View {
    let place: TelegramPlace

    @State private var tab: TelegramPlace.Tab
    @State private var talk: TelegramTalk

    init(place: TelegramPlace) {
        self.place = place
        _tab = State(initialValue: place.tab)
        _talk = State(initialValue: TelegramTalk(chat: place.chat ?? 0, topic: place.topic))
    }

    #if DEBUG
    init(sample: TelegramTalk) {
        place = TelegramPlace(chat: 1, title: "Nhóm xem phim")
        _tab = State(initialValue: .chat)
        _talk = State(initialValue: sample)
    }
    #endif

    var body: some View {
        VStack(spacing: 0) {
            SlideTabs(items: TelegramPlace.Tab.allCases, picked: $tab) { $0.rawValue }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            switch tab {
            case .chat: TelegramTalkView(talk: talk, first: place.message)
            case .video: TelegramMediaScreen(place: place, only: .video)
            case .photo: TelegramMediaScreen(place: place, only: .photo)
            case .file: TelegramMediaScreen(place: place, only: .file)
            }
        }
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle(place.title.isEmpty ? "Telegram" : place.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.background, for: .navigationBar)
    }
}

private struct TelegramTalkView: View {
    let talk: TelegramTalk
    let first: Int64

    @Environment(Playback.self) private var playback
    @Environment(DownloadManager.self) private var downloads
    @Environment(PikPakModel.self) private var pikpak
    @Environment(NasModel.self) private var nas

    @State private var text = ""
    @State private var reply: TelegramMessage?
    @State private var busy = false
    @State private var note: String?
    @State private var sheet: Sheet?
    @State private var deleting: Deleting?
    @Environment(\.goTelegram) private var go
    @State private var preview: URL?
    @State private var picks = false
    @State private var photos = false
    @State private var picked: [PhotosPickerItem] = []
    /// Tin nằm ở mép dưới màn hình.
    @State private var spot: Int64?
    @State private var anchor = UnitPoint.top
    @FocusState private var typing: Bool

    private enum Sheet: Identifiable {
        case photo(TelegramMedia), forward(TelegramMessage), search, link(String)
        var id: String {
            switch self {
            case let .photo(m): return "p" + m.id
            case let .forward(m): return "f\(m.id)"
            case .search: return "s"
            case let .link(l): return "l" + l
            }
        }
    }

    private struct Deleting: Identifiable {
        let message: TelegramMessage
        let everyone: Bool, me: Bool
        var id: Int64 { message.id }
    }

    private var model: TelegramModel { .shared }
    private var chat: TelegramChat? { model.chat(talk.chat) }
    private var isGroup: Bool { chat.map { $0.kind == .group } ?? true }

    var body: some View {
        list
            .safeAreaInset(edge: .bottom, spacing: 0) { footer }
            .overlay(alignment: .top) { if let note { banner(note) } }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Tìm trong chat", systemImage: "magnifyingglass") { sheet = .search } }
            }
            .quickLookPreview($preview)
            .sheet(item: $sheet) { panel($0) }
            .modifier(Picking(files: $picks, photos: $photos, picked: $picked, gotFiles: { files in
                work { try await sendEach(files) { try await send(try TelegramOutbox.copy($0), asPhoto: false) } }
            }, gotPhotos: { items in
                work { try await sendEach(items) { try await sendPicked($0) } }
            }))
            .asksFirst("Xoá tin nhắn này?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible, presenting: deleting) { ask in
                if ask.everyone { Button("Xoá cho mọi người", role: .destructive) { work { try await TelegramTalk.delete(ask.message, forEveryone: true) } } }
                if ask.me { Button("Chỉ xoá ở phía mình", role: .destructive) { work { try await TelegramTalk.delete(ask.message, forEveryone: false) } } }
                Button("Huỷ", role: .cancel) {}
            }
            .onChange(of: TelegramGets.shared.error) { if let error = TelegramGets.shared.error { note = error } }
            .task { await talk.appeared(at: first) }
            .onDisappear { talk.disappeared() }
            // Ra app rồi quay lại: các tin tới trong lúc đó giờ mới là đã đọc.
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in talk.markRead() }
    }

    private struct Picking: ViewModifier {
        @Binding var files: Bool
        @Binding var photos: Bool
        @Binding var picked: [PhotosPickerItem]
        let gotFiles: ([URL]) -> Void
        let gotPhotos: ([PhotosPickerItem]) -> Void

        func body(content: Content) -> some View {
            content
                .onChange(of: files) {
                    guard files else { return }
                    files = false
                    Task {
                        let got = await FilePicker.pick(many: true)
                        if !got.isEmpty { gotFiles(got) }
                    }
                }
                .photosPicker(isPresented: $photos, selection: $picked, maxSelectionCount: 10, matching: .any(of: [.images, .videos]))
                .onChange(of: picked) {
                    guard !picked.isEmpty else { return }
                    let items = picked
                    picked = []
                    gotPhotos(items)
                }
        }
    }

    @ViewBuilder private func panel(_ which: Sheet) -> some View {
        switch which {
        case let .photo(photo): TelegramPhoto(photo: photo)
        case let .forward(message): TelegramForward(message: message) { note = $0 }
        case .search: TelegramSearch(talk: talk) { found in Task { await talk.jump(to: found.id) } }
        case let .link(link):
            if pikpak.isLoggedIn || (nas.torrentServer != nil && link.lowercased().hasPrefix("magnet:")) {
                AddLinksSheet(initial: link) {}
            } else {
                ContentUnavailableView("Chưa đăng nhập PikPak", systemImage: "person.crop.circle.badge.xmark",
                                       description: Text("Anh đăng nhập ở mục PikPak rồi bấm lại link này nhé."))
                    .presentationDetents([.medium])
            }
        }
    }

    /// Danh sách lật ngược: tin mới nhất nằm ở "đầu", nên tải thêm tin cũ không làm nhảy chỗ đang đọc.
    private var list: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 0) {
                if !talk.reachedEnd {
                    ProgressView().padding(14).upright().onAppear { Task { await talk.newer() } }
                }
                ForEach(Array(talk.messages.enumerated()), id: \.element.id) { i, message in
                    let before = i + 1 < talk.messages.count ? talk.messages[i + 1] : nil
                    row(message, after: before)
                        .upright()
                        .id(message.id)
                        .onAppear { if i >= talk.messages.count - 8 { Task { await talk.older() } } }
                }
                if talk.isLoading { ProgressView().padding(20).upright() }
                if let error = talk.error {
                    VStack(spacing: 6) {
                        Text(error).font(.subheadline).foregroundStyle(Palette.tabActive).multilineTextAlignment(.center)
                        Button("Thử lại") { Task { if talk.messages.isEmpty { await talk.newest() } else { await talk.older() } } }.frame(minHeight: 44)
                    }
                    .padding(20)
                    .upright()
                } else if talk.messages.isEmpty && !talk.isLoading {
                    Text("Chưa có tin nhắn").foregroundStyle(Palette.textMuted).padding(40).upright()
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .scrollTargetLayout()
        }
        .scrollPosition(id: $spot, anchor: anchor)
        .upright()
        .scrollDismissesKeyboard(.immediately)
        .overlay(alignment: .bottomTrailing) { if showsDown { down } }
        .onChange(of: talk.messages.first?.id) { old, new in
            // Đang ở cuối, hoặc vừa tự gửi: theo xuống tin mới. Đang đọc tin cũ thì đứng yên.
            guard talk.reachedEnd, let new, spot == nil || spot == old || talk.messages.first?.isMine == true else { return }
            scroll(to: new)
        }
        .onChange(of: talk.marked) {
            guard talk.marked != 0 else { return }
            let id = talk.marked
            Task {
                // Danh sách vừa thay hết: chờ vẽ xong mới cuộn tới được.
                try? await Task.sleep(for: .milliseconds(80))
                scroll(to: id, centered: true)
            }
        }
        .environment(\.openURL, OpenURLAction { url in
            follow(url)
            return .handled
        })
    }

    // MARK: - Các dòng

    @ViewBuilder private func row(_ message: TelegramMessage, after before: TelegramMessage?) -> some View {
        let day = Calendar.current.isDate(Date(timeIntervalSince1970: message.date), inSameDayAs: Date(timeIntervalSince1970: before?.date ?? 0))
        VStack(spacing: 0) {
            if !day {
                Text(Self.day(message.date))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.textMuted)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Palette.surface, in: Capsule())
                    .padding(.vertical, 10)
            }
            if message.body.isNotice {
                Text([message.isFromChat ? "" : model.sender(message.senderId, isChat: false), message.body.plain].filter { !$0.isEmpty }.joined(separator: " "))
                    .font(.footnote)
                    .foregroundStyle(Palette.textMuted)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 6)
            } else {
                let joined = day && before?.senderId == message.senderId && before?.isMine == message.isMine && before?.body.isNotice == false
                HStack(spacing: 0) {
                    if message.isMine { Spacer(minLength: 52) }
                    // Phải tự đưa hình xem trước: iOS chụp từ danh sách đã lật thì ra ô trống.
                    bubble(message, named: !joined)
                        .contextMenu { menu(message) } preview: { bubble(message, named: true).padding(6).background(Palette.background) }
                    if !message.isMine { Spacer(minLength: 52) }
                }
                .padding(.top, joined ? 3 : 9)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func bubble(_ message: TelegramMessage, named: Bool) -> TelegramBubble {
        TelegramBubble(message: message, quoted: message.replyTo == 0 ? nil : talk.message(message.replyTo),
                       name: !named || message.isMine || !isGroup ? "" : model.sender(message.senderId, isChat: message.isFromChat),
                       isRead: message.id <= (chat?.readOutbox ?? 0), isMarked: talk.marked == message.id,
                       open: { open(message) }, openQuote: { Task { await talk.jump(to: message.replyTo) } })
    }

    static func day(_ date: Double) -> String {
        let when = Date(timeIntervalSince1970: date)
        if Calendar.current.isDateInToday(when) { return "Hôm nay" }
        if Calendar.current.isDateInYesterday(when) { return "Hôm qua" }
        return when.formatted(.dateTime.day().month().year().locale(Locale(identifier: "vi")))
    }

    @ViewBuilder private func menu(_ message: TelegramMessage) -> some View {
        if case .failed = message.delivery { Button("Gửi lại", systemImage: "arrow.clockwise") { work { try await talk.resend(message) } } }
        if writes { Button("Trả lời", systemImage: "arrowshape.turn.up.left") { reply = message; typing = true } }
        if let media = message.body.media {
            if media.kind != .photo { Button(media.kind == .video || media.isSound ? "Phát ngay" : "Mở", systemImage: media.kind == .file && !media.isSound ? "doc" : "play") { open(message) } }
            if media.canSave {
                Button("Lưu vào Tải về", systemImage: "arrow.down.to.line") {
                    downloads.add(LibraryEntry(media))
                    note = "Đã thêm vào tab Tải về."
                }
                Button("Gửi lên PikPak", systemImage: "icloud.and.arrow.up") { toPikPak(media) }
            }
        }
        ForEach(message.torrents.prefix(3), id: \.self) { link in
            Button(link.lowercased().hasPrefix("ed2k") ? "Mở link ed2k" : "Mở link magnet", systemImage: "link") { sheet = .link(link) }
        }
        if !message.body.plain.isEmpty { Button("Sao chép chữ", systemImage: "doc.on.doc") { UIPasteboard.general.string = message.body.plain; note = "Đã sao chép" } }
        if message.canSave { Button("Chuyển tiếp", systemImage: "arrowshape.turn.up.right") { sheet = .forward(message) } }
        if chat?.supergroup ?? 0 != 0 {
            Button("Sao chép link tin", systemImage: "link") {
                work {
                    UIPasteboard.general.string = try await TelegramTalk.address(chat: message.chatId, message: message.id).link
                    note = "Đã sao chép link"
                }
            }
        }
        Button("Xoá", systemImage: "trash", role: .destructive) {
            Task {
                let can = await TelegramTalk.deletion(of: message)
                if can.everyone || can.me { deleting = Deleting(message: message, everyone: can.everyone, me: can.me) } else { note = "Telegram không cho xoá tin này." }
            }
        }
    }

    private func open(_ message: TelegramMessage) {
        guard let media = message.body.media else { return }
        switch media.kind {
        case .photo: sheet = .photo(media)
        case .video: playback.play(LibraryEntry(media).playItem, folder: talk.messages.reversed().compactMap(\.body.media).filter { $0.kind == .video }.map { LibraryEntry($0) })
        case .file:
            if media.isSound { return playback.play(LibraryEntry(media).playItem, folder: []) }
            guard media.canSave else { note = "Kênh này không cho lưu nội dung."; return }
            switch TelegramGets.shared.state(media) {
            case let .ready(url): preview = url
            case .loading: TelegramGets.shared.stop(media)
            case .none: TelegramGets.shared.start(media) { url in if preview == nil { preview = url } }
            }
        }
    }

    // MARK: - Link

    private func follow(_ url: URL) {
        switch TelegramText.door(url) {
        case let .pikpak(link):
            if pikpak.isLoggedIn, let share = PastedLinks(link).shares.first { pikpak.openShare(share) } else { sheet = .link(link) }
        case let .page(page): downloads.pageToOpen = page
        case let .telegram(link):
            Task {
                if let place = await model.place(of: link) {
                    if place.chat == talk.chat && place.message != 0 { await talk.jump(to: place.message) } else { go(place) }
                } else if let page = URL(string: link), page.scheme != "tg" { downloads.pageToOpen = page } else { note = "Không mở được link này." }
            }
        case .system: UIApplication.shared.open(url)
        }
    }

    private func toPikPak(_ media: TelegramMedia) {
        guard pikpak.isLoggedIn else { note = "Anh đăng nhập PikPak trước nhé."; return }
        work { note = try await pikpak.take(media) }
    }

    // MARK: - Gửi

    private var writes: Bool {
        #if DEBUG
        if talk.chat == 1 { return true }
        #endif
        return chat.map { model.canWrite($0) } ?? false
    }

    @ViewBuilder private var footer: some View {
        if writes {
            VStack(spacing: 0) {
                if let reply {
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 2).fill(Palette.accent).frame(width: 3, height: 34)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(reply.isMine ? "Bạn" : model.sender(reply.senderId, isChat: reply.isFromChat)).font(.footnote.weight(.semibold)).foregroundStyle(Palette.tabActive)
                            Text(reply.line).font(.footnote).foregroundStyle(Palette.textMuted).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Button("Thôi trả lời", systemImage: "xmark") { self.reply = nil }.labelStyle(.iconOnly).frame(width: 44, height: 44)
                    }
                    .padding(.leading, 14)
                }
                HStack(alignment: .bottom, spacing: 6) {
                    Menu {
                        Button("Ảnh, video", systemImage: "photo.on.rectangle") { photos = true }
                        Button("File", systemImage: "folder") { picks = true }
                    } label: {
                        Image(systemName: "paperclip").font(.title3).frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Gửi ảnh hoặc file")
                    TextField("", text: $text, prompt: Text("Nhắn tin").foregroundStyle(Palette.textMuted), axis: .vertical)
                        .focused($typing)
                        .lineLimit(1...5)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
                        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Palette.fieldBorder))
                    Button(action: sendText) {
                        ZStack {
                            if busy { ProgressView() } else { Image(systemName: "arrow.up").font(.body.weight(.bold)) }
                        }
                        .frame(width: 44, height: 44)
                        .accentPlate(in: Circle())
                        .opacity(trimmed.isEmpty && !busy ? 0.7 : 1)
                    }
                    .disabled(trimmed.isEmpty || busy)
                    .accessibilityLabel("Gửi")
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
            }
            .foregroundStyle(Palette.text)
            .buttonStyle(.plain)
            .background(Palette.tabBar)
        } else if let chat, chat.supergroup != 0, chat.order == 0 {
            Button { work { try await talk.join() } } label: {
                Text(chat.kind == .channel ? "Theo dõi kênh" : "Vào nhóm").font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 48)
                    .accentPlate(in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .padding(10)
            .background(Palette.tabBar)
        }
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func sendText() {
        let words = trimmed, to = reply?.id ?? 0, had = reply
        guard !words.isEmpty, !busy else { return }
        text = ""
        reply = nil
        busy = true
        Task {
            do { try await talk.send(words, replyTo: to) } catch {
                note = errorText(error)
                if text.isEmpty { text = words; reply = had } // gửi hỏng thì trả lại chữ
            }
            busy = false
        }
    }

    private func send(_ file: URL, asPhoto: Bool) async throws {
        let to = reply?.id ?? 0, caption = trimmed, had = reply
        reply = nil
        text = ""
        do { try await talk.send(file: file, asPhoto: asPhoto, caption: caption, replyTo: to) } catch {
            if text.isEmpty { text = caption; reply = had } // gửi hỏng thì trả lại chữ
            throw error
        }
    }

    /// Mục nào hỏng thì bỏ qua, gửi tiếp các mục sau rồi báo một lần.
    private func sendEach<T>(_ all: [T], _ one: (T) async throws -> Void) async throws {
        var bad = 0, why = ""
        for item in all {
            do { try await one(item) } catch {
                guard let text = errorText(error) else { throw error }
                bad += 1
                why = text
            }
        }
        if bad > 0 { throw NasError(all.count == 1 ? why : "\(bad) trong \(all.count) mục chưa gửi được: \(why)") }
    }

    private func sendPicked(_ item: PhotosPickerItem) async throws {
        let isVideo = item.supportedContentTypes.contains { $0.conforms(to: .movie) }
        if isVideo {
            guard let movie = try await item.loadTransferable(type: TelegramOutbox.Movie.self) else { throw NasError("Không đọc được video này.") }
            try await send(movie.file, asPhoto: false)
        } else {
            guard let data = try await item.loadTransferable(type: Data.self), let jpeg = UIImage(data: data)?.jpegData(compressionQuality: 0.9) else { throw NasError("Không đọc được ảnh này.") }
            let file = try TelegramOutbox.place("anh.jpg")
            try jpeg.write(to: file)
            try await send(file, asPhoto: true)
        }
    }

    private func work(_ job: @escaping @MainActor () async throws -> Void) {
        busy = true
        Task {
            do { try await job() } catch { note = errorText(error) }
            busy = false
        }
    }

    // MARK: - Nút phụ

    private var showsDown: Bool {
        guard let first = talk.messages.first else { return false }
        if !talk.reachedEnd { return true }
        guard let spot, let i = talk.messages.firstIndex(where: { $0.id == spot }) else { return false }
        return first.id != spot && i > 6
    }

    /// Danh sách đã lật nên "top" là mép dưới màn hình.
    private func scroll(to id: Int64, centered: Bool = false) {
        anchor = centered ? .center : .top
        withAnimation(.easeOut(duration: 0.25)) { spot = id }
        guard centered else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            anchor = .top
        }
    }

    private var down: some View {
        Button {
            Task {
                if !talk.reachedEnd { await talk.newest() }
                if let id = talk.messages.first?.id { scroll(to: id) }
            }
        } label: {
            Image(systemName: "chevron.down").font(.body.weight(.bold)).frame(width: 44, height: 44)
                .background(Palette.surfaceRaised, in: Circle())
                .shadow(color: Palette.shade(0.35), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.text)
        .padding(12)
        .accessibilityLabel("Tới tin mới nhất")
    }

    private func banner(_ words: String) -> some View {
        Text(words)
            .font(.subheadline)
            .foregroundStyle(Palette.text)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 16))
            .shadow(color: Palette.shade(0.35), radius: 6, y: 2)
            .padding(12)
            .task(id: words) {
                try? await Task.sleep(for: .seconds(3))
                if !Task.isCancelled { note = nil }
            }
    }
}

private extension View {
    /// Lật theo chiều dọc: đặt trên cả danh sách rồi trên từng dòng.
    func upright() -> some View { scaleEffect(x: 1, y: -1) }
}

// MARK: - Bong bóng tin

private struct TelegramBubble: View {
    let message: TelegramMessage
    let quoted: TelegramMessage?
    let name: String
    let isRead: Bool
    let isMarked: Bool
    let open: () -> Void
    let openQuote: () -> Void

    private var model: TelegramModel { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !name.isEmpty { Text(name).font(.footnote.weight(.semibold)).foregroundStyle(Palette.tabActive).lineLimit(1).secret() }
            if let from { Text("Chuyển tiếp từ " + from).font(.footnote.italic()).foregroundStyle(soft).lineLimit(1).secret() }
            if message.replyTo != 0 { quote }
            content
            if !message.body.plain.isEmpty && message.body.sticker == 0 {
                Text(message.body.text)
                    .font(.body)
                    .tint(message.isMine ? Palette.onAccent : Palette.accent2)
                    .fixedSize(horizontal: false, vertical: true)
                    .secret()
            }
            foot
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(message.isMine ? Palette.accentButton : Palette.surface, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Palette.accent2, lineWidth: isMarked ? 2 : 0))
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 18))
        .foregroundStyle(message.isMine ? Palette.onAccent : Palette.text)
    }

    private var soft: Color { message.isMine ? Palette.onAccent.opacity(0.78) : Palette.textMuted }

    private var from: String? {
        switch message.forwardedFrom {
        case let .user(id): return model.sender(id, isChat: false).nonEmpty ?? "một người"
        case let .chat(id): return model.sender(id, isChat: true).nonEmpty ?? "một kênh"
        case let .name(name): return name.nonEmpty ?? "một người"
        case nil: return nil
        }
    }

    private var quote: some View {
        Button(action: openQuote) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 2).fill(message.isMine ? Palette.onAccent : Palette.accent).frame(width: 3)
                VStack(alignment: .leading, spacing: 1) {
                    if let quoted {
                        Text(quoted.isMine ? "Bạn" : model.sender(quoted.senderId, isChat: quoted.isFromChat).nonEmpty ?? "Tin trước").font(.footnote.weight(.semibold))
                    }
                    Text(message.replyQuote.nonEmpty ?? quoted?.line ?? "Trả lời một tin").font(.footnote).foregroundStyle(soft).lineLimit(2)
                }
                .secret()
            }
            .fixedSize(horizontal: false, vertical: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tới tin được trả lời")
    }

    @ViewBuilder private var content: some View {
        if message.body.sticker != 0 {
            TelegramPicture(file: message.body.sticker, mini: nil, back: .clear) { Text(message.body.plain).font(.system(size: 54)) }
                .frame(width: 120, height: 120 / message.body.shape)
        } else if let media = message.body.media {
            switch media.kind {
            case .photo, .video:
                Button(action: open) {
                    TelegramPicture(file: media.view, mini: media.mini) { Image(systemName: media.kind == .video ? "play.rectangle" : "photo").font(.title) }
                        .aspectRatio(message.body.shape, contentMode: .fit)
                        .frame(maxWidth: message.body.shape < 0.9 ? 220 : 290)
                        .secret(20)
                        .overlay { if media.kind == .video { Image(systemName: "play.fill").font(.title2).frame(width: 54, height: 54).background(.black.opacity(0.55), in: Circle()).foregroundStyle(.white) } }
                        .overlay(alignment: .bottomLeading) {
                            if media.kind == .video {
                                Text([media.seconds > 0 ? clock(media.seconds * 1000) : "", media.size > 0 ? PikPakFile.sizeText(media.size) : ""].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.caption.monospacedDigit())
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(.black.opacity(0.6), in: Capsule())
                                    .foregroundStyle(.white)
                                    .padding(6)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityLabel((media.kind == .video ? "Phát " : "Xem ảnh ") + media.title)
            case .file:
                Button(action: open) { TelegramFileLine(media: media, soft: soft) }.buttonStyle(.plain)
            }
        }
    }

    private var foot: some View {
        HStack(spacing: 5) {
            if message.isEdited { Text("đã sửa") }
            Text(Date(timeIntervalSince1970: message.date), format: .dateTime.hour().minute())
            if message.isMine {
                switch message.delivery {
                case .sending: Image(systemName: "clock").accessibilityLabel("Đang gửi")
                case let .failed(why): Label(why.isEmpty ? "Chưa gửi được" : why, systemImage: "exclamationmark.circle").lineLimit(2)
                case .sent: Text(isRead ? "Đã xem" : "Đã gửi")
                }
            }
        }
        .font(.caption2)
        .foregroundStyle(soft)
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}

/// File trong tin hoặc trong Kho file: tên, dung lượng, tiến độ tải.
struct TelegramFileLine: View {
    let media: TelegramMedia
    var soft = Palette.textMuted
    /// Tên chat và ngày, chỉ có ở Kho file.
    var from = ""

    var body: some View {
        let state = TelegramGets.shared.state(media)
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Palette.thumb)
                switch state {
                case let .loading(share):
                    Circle().trim(from: 0, to: max(0.03, share)).stroke(Palette.tabActive, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90)).padding(7)
                    Image(systemName: "stop.fill").font(.caption)
                case .ready: Image(systemName: "checkmark").font(.body.weight(.bold))
                case .none:
                    if media.isSound { Image(systemName: "play.fill") } else {
                        let ext = (media.name as NSString).pathExtension.uppercased()
                        if ext.isEmpty || ext.count > 5 { Image(systemName: "doc") } else { Text(ext).font(.caption2.weight(.bold)) }
                    }
                }
            }
            .foregroundStyle(Palette.text)
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(media.name).lineLimit(2).truncationMode(.middle).multilineTextAlignment(.leading).secret()
                Text(status(state)).font(.footnote.monospacedDigit()).foregroundStyle(soft)
                if !from.isEmpty { Text(from).font(.footnote).foregroundStyle(soft).lineLimit(1).secret() }
            }
        }
        .contentShape(Rectangle())
    }

    private func status(_ state: TelegramGets.State) -> String {
        let size = media.size > 0 ? PikPakFile.sizeText(media.size) : ""
        switch state {
        case let .loading(share): return "Đang tải \(Int(share * 100))% · bấm để dừng"
        case .ready: return [size, "đã tải, bấm để mở"].filter { !$0.isEmpty }.joined(separator: " · ")
        case .none:
            return [media.seconds > 0 ? clock(media.seconds * 1000) : "", size, media.isSound ? "" : "bấm để tải"].filter { !$0.isEmpty }.joined(separator: " · ")
        }
    }
}

// MARK: - Chuyển tiếp, tìm

private struct TelegramForward: View {
    let message: TelegramMessage
    let done: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var error: String?
    @State private var busy = false

    private var model: TelegramModel { .shared }

    var body: some View {
        let words = SearchIndex.fold(search.trimmingCharacters(in: .whitespaces))
        let chats = model.chats.filter { model.canWrite($0) && !model.isSaved($0) && (words.isEmpty || SearchIndex.fold($0.title).contains(words)) }
        NavigationStack {
            List {
                Section {
                    Button { go { try await model.savedChat().id } } label: { Label("Tin nhắn đã lưu", systemImage: "bookmark.fill") }
                    ForEach(chats) { chat in
                        Button { go { chat.id } } label: {
                            Label(chat.title, systemImage: chat.kind == .person ? "person" : chat.kind == .group ? "person.2" : "megaphone").lineLimit(1)
                        }
                    }
                } footer: { if let error { Text(error).foregroundStyle(Palette.tabActive) } }
                .listRowBackground(Palette.surface)
                .listRowSeparatorTint(Palette.border)
            }
            .disabled(busy)
            .foregroundStyle(Palette.text)
            .scrollContentBackground(.hidden)
            .background(Palette.background.ignoresSafeArea())
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Tìm chat")
            .navigationTitle("Chuyển tiếp tới")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Huỷ") { dismiss() } } }
        }
        .tint(Palette.tabActive)
    }

    private func go(_ target: @escaping @MainActor () async throws -> Int64) {
        busy = true
        Task {
            do {
                try await TelegramTalk.forward(message, to: try await target())
                done("Đã chuyển tiếp")
                dismiss()
            } catch { self.error = errorText(error) }
            busy = false
        }
    }
}

private struct TelegramSearch: View {
    let talk: TelegramTalk
    let pick: (TelegramMessage) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var words = ""
    @State private var found: [TelegramMessage]?
    @State private var error: String?
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    TextField("", text: $words, prompt: Text("Chữ trong tin hoặc tên file").foregroundStyle(Palette.textMuted))
                        .focused($typing)
                        .submitLabel(.search)
                        .clearable($words)
                        .modifier(FieldBox())
                    if let error { Text(error).font(.subheadline).foregroundStyle(Palette.tabActive) }
                    if let found {
                        if found.isEmpty { Text("Không thấy tin nào").foregroundStyle(Palette.textMuted).frame(maxWidth: .infinity).padding(.top, 20) }
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(found) { message in
                                Button {
                                    dismiss()
                                    pick(message)
                                } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(message.line).lineLimit(2).multilineTextAlignment(.leading).secret()
                                        Text(TelegramTalkView.day(message.date)).font(.footnote).foregroundStyle(Palette.textMuted)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                Divider().overlay(Palette.border)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .foregroundStyle(Palette.text)
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("Tìm trong chat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Đóng") { dismiss() } } }
        }
        .tint(Palette.tabActive)
        .onAppear { typing = true }
        .task(id: words) {
            let ask = words.trimmingCharacters(in: .whitespaces)
            guard !ask.isEmpty else { found = nil; return }
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            do {
                let got = try await talk.search(ask)
                guard !Task.isCancelled else { return }
                found = got
                error = nil
            } catch { if !Task.isCancelled { self.error = errorText(error) } }
        }
    }
}

/// Nơi chép file chờ gửi: TDLib còn đọc tới khi gửi xong, nên giữ lại rồi dọn sau vài ngày.
enum TelegramOutbox {
    private static let home = URL.cachesDirectory.appending(path: "telegram-gui")

    static func place(_ name: String) throws -> URL {
        let folder = home.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: name)
    }

    static func copy(_ file: URL) throws -> URL {
        let opened = file.startAccessingSecurityScopedResource()
        defer { if opened { file.stopAccessingSecurityScopedResource() } }
        let target = try place(file.lastPathComponent)
        try FileManager.default.copyItem(at: file, to: target)
        return target
    }

    static func tidy() {
        let files = FileManager.default
        for folder in (try? files.contentsOfDirectory(at: home, includingPropertiesForKeys: [.creationDateKey])) ?? [] {
            if let made = (try? folder.resourceValues(forKeys: [.creationDateKey]))?.creationDate, made < Date().addingTimeInterval(-3 * 86_400) { try? files.removeItem(at: folder) }
        }
    }

    struct Movie: Transferable {
        let file: URL
        static var transferRepresentation: some TransferRepresentation {
            FileRepresentation(importedContentType: .movie) { Movie(file: try TelegramOutbox.copy($0.file)) }
        }
    }
}

extension PikPakModel {
    /// Nhờ PikPak tự tải phim từ link của tin; chỉ được với kênh, nhóm công khai. Trả về lời báo.
    func take(_ media: TelegramMedia) async throws -> String {
        let message = try await TelegramTalk.address(chat: media.chatId, message: media.messageId)
        guard message.isPublic else { throw NasError("Chat này không công khai nên PikPak không tải được. Anh dùng Lưu vào Tải về nhé.") }
        try await addOffline(message.link)
        return "Đã gửi lên PikPak. Phim về kho sau ít phút."
    }
}
