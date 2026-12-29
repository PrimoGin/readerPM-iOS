import QuickLook
import SwiftUI

/// "Kho file": file trong mọi chat, tìm theo tên và lọc theo loại; tải ngay trong app rồi mở. Chuyển từ `TgFilesActivity`.
struct TelegramStore: View {
    enum Kind: String, CaseIterable, Identifiable {
        case book = "Ebook", pack = "File nén", subtitle = "Phụ đề", app = "App", all = "Tất cả", got = "Đã tải"

        var id: String { rawValue }
        var types: [String] {
            switch self {
            case .book: return ["epub", "pdf", "mobi", "azw3", "azw", "fb2", "djvu"]
            case .pack: return ["zip", "rar", "7z"]
            case .subtitle: return ["srt", "ass", "vtt"]
            case .app: return ["ipa", "apk"]
            case .all, .got: return []
            }
        }

        func fits(_ name: String) -> Bool { types.isEmpty || types.contains((name as NSString).pathExtension.lowercased()) }
    }

    @Environment(DownloadManager.self) private var downloads
    @Environment(PikPakModel.self) private var pikpak
    @State private var kind = Kind.book
    @State private var words = ""
    @State private var items: [TelegramMedia] = []
    @State private var next = ""
    @State private var loading = false
    @State private var error: String?
    @State private var note: String?
    @State private var preview: URL?
    @Environment(\.goTelegram) private var go

    private var telegram: TelegramModel { .shared }
    private var gets: TelegramGets { .shared }
    private var query: String { words.trimmingCharacters(in: .whitespaces) }

    private struct Ask: Equatable { let kind: Kind, query: String }
    private var ask: Ask { Ask(kind: kind, query: query) }

    var body: some View {
        TopScroll {
            VStack(alignment: .leading, spacing: 14) {
                TextField("", text: $words, prompt: Text("Tìm tên file trong mọi chat").foregroundStyle(Palette.textMuted))
                    .submitLabel(.search)
                    .clearable($words)
                    .modifier(FieldBox())
                TelegramChips(all: Kind.allCases, picked: $kind)
                if let note { Text(note).font(.subheadline).foregroundStyle(Palette.tabActive) }
                if let error = error ?? gets.error { Text(error).font(.subheadline).foregroundStyle(Palette.tabActive) }
                if items.isEmpty && !loading && error == nil {
                    Text(empty).foregroundStyle(Palette.textMuted).frame(maxWidth: .infinity).multilineTextAlignment(.center).padding(.top, 30)
                }
                if !items.isEmpty { list }
                if loading { ProgressView().frame(maxWidth: .infinity).padding(.vertical, 20) }
            }
            .padding(16)
        }
        .foregroundStyle(Palette.text)
        .scrollDismissesKeyboard(.immediately)
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("Kho file")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.background, for: .navigationBar)
        .quickLookPreview($preview)
        .task(id: ask) {
            if !query.isEmpty { try? await Task.sleep(for: .milliseconds(450)) }
            guard !Task.isCancelled else { return }
            items = []
            next = ""
            error = nil
            note = nil
            await load(ask)
        }
    }

    private var empty: String {
        if kind == .got { return query.isEmpty ? "Chưa tải file nào từ Telegram để mở trong app." : "Không có file nào khớp “\(query)”." }
        if query.isEmpty { return kind == .all ? "Gõ tên file để tìm trong mọi chat, hoặc chọn một loại ở trên." : "Chưa thấy \(kind.rawValue.lowercased()) nào trong các chat." }
        return "Không có file nào khớp “\(query)”."
    }

    private var list: some View {
        LazyVStack(spacing: 0) {
            ForEach(items) { item in
                Button { open(item) } label: {
                    HStack(spacing: 0) {
                        TelegramFileLine(media: item, from: from(item))
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 9)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu { menu(item) }
                .onAppear { if item.id == items.last?.id, !next.isEmpty { Task { await more(ask) } } }
                if item.id != items.last?.id { Divider().overlay(Palette.border) }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
    }

    private func from(_ item: TelegramMedia) -> String {
        [telegram.chat(item.chatId).map { telegram.title($0) } ?? "", Date(timeIntervalSince1970: item.date).formatted(date: .numeric, time: .omitted)]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }

    @ViewBuilder private func menu(_ item: TelegramMedia) -> some View {
        if item.canSave {
            Button("Lưu vào Tải về", systemImage: "arrow.down.to.line") {
                downloads.add(LibraryEntry(item))
                note = "Đã thêm vào tab Tải về."
            }
            Button("Gửi lên PikPak", systemImage: "icloud.and.arrow.up") {
                guard pikpak.isLoggedIn else { note = "Anh đăng nhập PikPak trước nhé."; return }
                Task { do { note = try await pikpak.take(item) } catch { self.error = errorText(error) } }
            }
        }
        Button("Mở chat chứa file", systemImage: "bubble.left") {
            go(TelegramPlace(chat: item.chatId, title: telegram.chat(item.chatId).map { telegram.title($0) } ?? "", message: item.messageId, whole: true))
        }
        if case .ready = gets.state(item) {
            Button("Xoá bản đã tải trong app", systemImage: "trash", role: .destructive) {
                Task {
                    await gets.forget(item)
                    if kind == .got { items.removeAll { $0.id == item.id } }
                }
            }
        }
    }

    private func open(_ item: TelegramMedia) {
        guard item.canSave else { note = "Kênh này không cho lưu nội dung."; return }
        switch gets.state(item) {
        case let .ready(url): preview = url
        case .loading: gets.stop(item)
        case .none: gets.start(item) { url in if preview == nil { preview = url } }
        }
    }

    // MARK: - Tìm

    private func load(_ mine: Ask) async {
        loading = true
        defer { if mine == ask { loading = false } }
        if mine.kind == .got {
            let words = SearchIndex.fold(mine.query)
            for id in gets.history {
                guard mine == ask, !Task.isCancelled else { return }
                if let item = try? await telegram.media(id), mine == ask, words.isEmpty || SearchIndex.fold(item.name).contains(words) { items.append(item) }
            }
        } else if mine.query.isEmpty {
            // Chưa gõ gì: tìm từng đuôi file của loại này rồi gộp lại, mới nhất đứng đầu.
            var all: [TelegramMedia] = []
            var failed: Error?
            await withTaskGroup(of: Result<[TelegramMedia], Error>.self) { group in
                for type in mine.kind.types {
                    group.addTask {
                        do { return .success(try await TelegramModel.shared.find(type, chat: nil, topic: nil, filter: .file, after: "").items) } catch { return .failure(error) }
                    }
                }
                for await got in group {
                    switch got {
                    case let .success(items): all += items.filter { mine.kind.fits($0.name) }
                    case let .failure(error): failed = error
                    }
                }
            }
            guard mine == ask, !Task.isCancelled else { return }
            var had = Set<String>()
            items = all.sorted { $0.date > $1.date }.filter { had.insert($0.id).inserted }
            if items.isEmpty, let failed { error = errorText(failed) }
        } else {
            await page(mine)
        }
    }

    private func more(_ mine: Ask) async {
        guard !loading else { return }
        loading = true
        defer { if mine == ask { loading = false } }
        await page(mine)
    }

    private func page(_ mine: Ask) async {
        do {
            // Lọc theo loại có khi còn rất ít: xem thêm vài trang cho đủ.
            var count = 0
            for _ in 0..<6 {
                let got = try await telegram.find(mine.query, chat: nil, topic: nil, filter: .file, after: next)
                guard mine == ask, !Task.isCancelled else { return }
                let had = Set(items.map(\.id))
                let new = got.items.filter { mine.kind.fits($0.name) && !had.contains($0.id) }
                items += new
                next = got.next
                count += new.count
                if next.isEmpty || count >= 8 { break }
            }
        } catch {
            guard mine == ask else { return }
            self.error = errorText(error)
        }
    }
}

/// Hàng nút chọn một trong vài loại, cuộn ngang được.
struct TelegramChips<Item: Identifiable & RawRepresentable & Equatable>: View where Item.RawValue == String {
    let all: [Item]
    @Binding var picked: Item

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(all) { item in
                    let on = item == picked
                    Button { picked = item } label: {
                        Text(item.rawValue)
                            .font(.subheadline.weight(on ? .semibold : .regular))
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .background(on ? Palette.accentButton : Palette.surface, in: Capsule())
                            .foregroundStyle(on ? Palette.onAccent : Palette.text)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }
}
