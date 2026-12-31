import Observation
import SwiftUI

/// Danh sách của tôi và các phim đã xem, giữ trên máy. Không đụng gì tới file trong kho.
@MainActor
@Observable
final class MyFilms {
    static let shared = MyFilms()

    struct Saved: Codable, Identifiable {
        let item: PlayItem
        var at = Date()
        var id: String { item.id }
    }

    private struct Book: Codable {
        var list: [Saved] = []
        var seen: [String: Date] = [:]
    }

    private var book: Book
    private static let file = URL.applicationSupportDirectory.appending(path: "phim-cua-toi.json")

    private init() { book = (try? Data(contentsOf: Self.file)).flatMap { try? JSONDecoder().decode(Book.self, from: $0) } ?? Book() }

    /// Mới thêm đứng trước.
    var list: [Saved] { book.list }
    func isListed(_ item: PlayItem) -> Bool { book.list.contains { $0.id == item.id } }
    func hasSeen(_ item: PlayItem) -> Bool { book.seen[item.id] != nil }

    func toggleList(_ item: PlayItem) {
        if isListed(item) { book.list.removeAll { $0.id == item.id } } else { book.list.insert(Saved(item: item), at: 0) }
        save()
    }

    /// Phim trong máy không còn thì bỏ khỏi danh sách. Trả về cách đưa lại, cho nút Hoàn tác.
    @discardableResult
    func dropMissing() -> () -> Void {
        let old = book.list
        book.list.removeAll { $0.item.source == .local && !FileManager.default.fileExists(atPath: LocalFiles.url($0.item.fileId).path(percentEncoded: false)) }
        guard book.list.count != old.count else { return {} }
        save()
        let left = Set(book.list.map(\.id))
        return { [self] in
            for (i, saved) in old.enumerated() where !left.contains(saved.id) && !isListed(saved.item) { book.list.insert(saved, at: min(i, book.list.count)) }
            save()
        }
    }

    func setSeen(_ item: PlayItem, _ on: Bool) {
        // Link trên web đổi mỗi lần mở, đánh dấu cũng không nhận ra lại được.
        guard item.source != .web, hasSeen(item) != on else { return }
        book.seen[item.id] = on ? Date() : nil
        if book.seen.count > 5000, let oldest = book.seen.min(by: { $0.value < $1.value })?.key { book.seen[oldest] = nil }
        save()
    }

    private func save() {
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(book).write(to: Self.file, options: .atomic)
    }
}

extension PlayItem.Source {
    var name: String {
        switch self {
        case .pikPak: return "PikPak"
        case .nas: return "NAS"
        case .local: return "Trên máy"
        case .linked: return "App Tệp"
        case .telegram: return "Telegram"
        case .web: return "Web"
        }
    }
}

struct MyListRoute: Hashable {}
struct PickRoute: Hashable { let source: LibrarySource }

/// Hai nút đầu Thư viện.
struct LibraryShortcuts: View {
    let source: LibrarySource
    let canPick: Bool

    var body: some View {
        HStack(spacing: 10) {
            NavigationLink(value: MyListRoute()) { label("Danh sách của tôi", "bookmark", MyFilms.shared.list.count) }
            if canPick { NavigationLink(value: PickRoute(source: source)) { label("Xem gì hôm nay?", "sparkles", 0) } }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }

    private func label(_ text: String, _ icon: String, _ count: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).foregroundStyle(Palette.accent2)
            Text(text).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
            if count > 0 { Text("\(count)").font(.footnote).foregroundStyle(Palette.textMuted) }
        }
        .foregroundStyle(Palette.text)
        .frame(maxWidth: .infinity, minHeight: 48)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
    }
}

struct MyListScreen: View {
    @Environment(Playback.self) private var playback

    var body: some View {
        let films = MyFilms.shared
        List {
            ForEach(films.list) { saved in
                Button { playback.play(saved.item) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "play.rectangle").font(.system(size: 22)).foregroundStyle(Palette.accent).frame(width: 28)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(saved.item.name).lineLimit(2).truncationMode(.middle).secret()
                            Text(saved.item.source.name + (films.hasSeen(saved.item) ? " · đã xem" : "")).font(.footnote).foregroundStyle(Palette.textMuted)
                            if let progress = playback.history.entries[saved.id]?.progress { ProgressView(value: progress).tint(Palette.accent) }
                        }
                    }
                    .frame(minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .swipeActions { Button("Bỏ", role: .destructive) { films.toggleList(saved.item) } }
                .contextMenu {
                    Button(films.hasSeen(saved.item) ? "Bỏ đánh dấu đã xem" : "Đánh dấu đã xem", systemImage: "checkmark.circle") {
                        films.setSeen(saved.item, !films.hasSeen(saved.item))
                    }
                    Button("Bỏ khỏi danh sách", systemImage: "bookmark.slash", role: .destructive) { films.toggleList(saved.item) }
                }
            }
            .listRowBackground(Palette.surface)
            .listRowSeparatorTint(Palette.border)
        }
        .foregroundStyle(Palette.text)
        .scrollContentBackground(.hidden)
        .background(Palette.background.ignoresSafeArea())
        .overlay {
            if films.list.isEmpty {
                Text("Bấm ⋯ ở cuối một phim rồi chọn “Thêm vào Danh sách của tôi”.")
                    .foregroundStyle(Palette.textMuted)
                    .multilineTextAlignment(.center)
                    .padding(40)
            }
        }
        .onAppear { films.dropMissing() }
        .navigationTitle("Danh sách của tôi")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.background, for: .navigationBar)
    }
}
