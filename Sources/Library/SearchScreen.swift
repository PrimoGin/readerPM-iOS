import Observation
import SwiftUI

/// Mở màn tìm kiếm cho một nguồn.
struct SearchRoute: Hashable {
    let source: LibrarySource
}

/// Đi hết các thư mục của một nguồn rồi giữ danh sách trong bộ nhớ để lọc theo tên.
@MainActor
@Observable
final class SearchIndex {
    struct Item: Identifiable {
        let entry: LibraryEntry
        /// Đường tới mục này, để phân biệt các file trùng tên.
        let place: String
        let key: String
        let id: String
    }

    private(set) var items: [Item] = []
    private(set) var folders = 0
    private(set) var running = false
    private(set) var error: String?
    /// Kho quá nhiều thư mục nên dừng giữa chừng.
    private(set) var cut = false

    @ObservationIgnored private var source: LibrarySource?
    @ObservationIgnored private var built = Date.distantPast
    @ObservationIgnored private var task: Task<Void, Never>?

    private static let limit = 2000

    static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).replacingOccurrences(of: "đ", with: "d")
    }

    /// Danh sách còn mới (10 phút) thì dùng lại.
    func build(_ new: LibrarySource, catalog: Catalog, again: Bool = false) {
        if !again && source == new && (running || Date().timeIntervalSince(built) < 600) { return }
        stop()
        source = new
        items = []
        folders = 0
        error = nil
        cut = false
        running = true
        let roots: [(folder: Folder, place: String)]
        switch new {
        case .pikPak: roots = [(folder: .pikPak(id: ""), place: "")]
        case .nas: roots = catalog.nas.servers.map { (folder: Folder.nas(server: $0.id, path: ""), place: $0.name) }
        case .local: roots = [(folder: .local(path: ""), place: "")]
        case .telegram: roots = []
        }
        task = Task {
            var queue = roots
            var refused = false
            while !queue.isEmpty, !refused, !Task.isCancelled {
                if folders >= Self.limit {
                    cut = true
                    break
                }
                // Ba thư mục một lượt: đủ nhanh mà không dồn dập vào PikPak.
                let batch = Array(queue.prefix(3))
                queue.removeFirst(batch.count)
                let jobs = batch.map { step in Task { try await catalog.list(step.folder) } }
                for (step, job) in zip(batch, jobs) {
                    do {
                        let found = try await job.value
                        guard !Task.isCancelled else { return }
                        for entry in found {
                            items.append(Item(entry: entry, place: step.place, key: Self.fold(entry.name),
                                              id: "\(items.count)"))
                            if let next = entry.folder {
                                queue.append((folder: next, place: step.place.isEmpty ? entry.name : step.place + " / " + entry.name))
                            }
                        }
                    } catch {
                        guard !Task.isCancelled else { return }
                        self.error = errorText(error)
                        // PikPak từ chối (hết phiên, chưa xác minh...): dừng, đừng hỏi dồn từng thư mục.
                        if error is PikPakError { refused = true }
                    }
                    folders += 1
                }
            }
            guard !Task.isCancelled else { return }
            running = false
            built = error == nil ? Date() : .distantPast
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        running = false
        built = .distantPast
    }

    /// Mọi từ đều phải có trong tên; gõ không dấu cũng ra.
    func matches(_ text: String) -> [Item] {
        let words = Self.fold(text).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        return Array(items.lazy.filter { item in words.allSatisfy { item.key.contains($0) } }.prefix(200))
    }
}

struct SearchScreen: View {
    let source: LibrarySource
    let index: SearchIndex

    @Environment(Catalog.self) private var catalog
    @Environment(Playback.self) private var playback
    @State private var text = ""
    @State private var searching = true

    var body: some View {
        let found = index.matches(text)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(status)
                    .font(.footnote)
                    .foregroundStyle(Palette.textMuted)
                    .padding(.horizontal, 20)
                if let error = index.error {
                    HStack {
                        Text("Có thư mục chưa đọc được: \(error)").font(.footnote)
                        Spacer()
                        Button("Đọc lại") { index.build(source, catalog: catalog, again: true) }
                            .font(.footnote.weight(.semibold))
                            .frame(minHeight: 44)
                    }
                    .foregroundStyle(Palette.tabActive)
                    .padding(.horizontal, 20)
                }
                if !found.isEmpty {
                    LazyVStack(spacing: 0) {
                        ForEach(found) { item in row(item) }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
                    .padding(.horizontal, 16)
                } else if !text.isEmpty && !index.running {
                    Text("Không thấy tên nào khớp.")
                        .foregroundStyle(Palette.textMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                }
            }
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("Tìm trong \(source.rawValue)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.background, for: .navigationBar)
        .searchable(text: $text, isPresented: $searching, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Tên phim, gõ không dấu cũng được")
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        // Phim trên máy đọc rất nhanh nên lần nào cũng đọc lại, khỏi sót phim vừa chép vào.
        .onAppear { index.build(source, catalog: catalog, again: source == .local) }
    }

    private var status: String {
        if index.running { return "Đang đọc kho: \(index.folders) thư mục, \(index.items.count) mục…" }
        if index.cut { return "Kho rất nhiều thư mục, app mới đọc \(index.folders) thư mục đầu." }
        return "\(index.items.count) mục trong \(index.folders) thư mục"
    }

    @ViewBuilder private func row(_ item: SearchIndex.Item) -> some View {
        let entry = item.entry
        VStack(alignment: .leading, spacing: 0) {
            if let folder = entry.folder {
                NavigationLink(value: FolderPlace(folder: folder, name: entry.name)) { FileRow(file: entry, place: item.place) }
            } else if entry.isVideo {
                Button { playback.play(entry.playItem) } label: {
                    FileRow(file: entry, progress: playback.history.entries[entry.playItem.id]?.progress, place: item.place)
                }
            } else {
                FileRow(file: entry, place: item.place)
            }
            Divider().overlay(Palette.border)
        }
        .buttonStyle(.plain)
    }
}
