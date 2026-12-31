import CryptoKit
import SwiftUI
import UniformTypeIdentifiers

/// Mọi phụ đề rời nằm chung một thư mục "Phu de" của app, mở được bằng app Tệp. File anh tự chép vào cũng nhận.
@MainActor
enum SavedSubtitles {
    nonisolated static let kinds: Set<String> = ["srt", "ass", "ssa", "vtt"]
    nonisolated static let folder = URL.documentsDirectory.appending(path: "Phu de")
    static let shown = "App Tệp → Trên iPhone → readerPM → Phu de"

    private static var movedOld = false
    /// File nào đã tải hoặc chọn cho phim nào: tên file → các phim (mã băm, trong tên phim có khi có link).
    private static var notes: [String: [String]] = (try? Data(contentsOf: notesFile)).flatMap { try? JSONDecoder().decode([String: [String]].self, from: $0) } ?? [:]
    private static let notesFile = URL.applicationSupportDirectory.appending(path: "phu-de.json")

    static func mark(_ item: PlayItem) -> String {
        SHA256.hash(data: Data(item.id.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    private static func keepNotes() {
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(notes).write(to: notesFile, options: .atomic)
    }

    private static func makeFolder() throws { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }

    /// Tới Bản 15 mỗi phim một thư mục ẩn, tên thư mục chính là mã băm của phim: dồn hết về thư mục chung.
    static func bringOld(again: Bool = false) {
        guard !movedOld || again else { return }
        movedOld = true
        let files = FileManager.default, old = URL.applicationSupportDirectory.appending(path: "subtitles")
        guard let films = try? files.contentsOfDirectory(at: old, includingPropertiesForKeys: nil), (try? makeFolder()) != nil else { return }
        for film in films {
            for file in (try? files.contentsOfDirectory(at: film, includingPropertiesForKeys: nil)) ?? [] {
                let to = free(file.lastPathComponent)
                if (try? files.moveItem(at: file, to: to)) != nil { notes[to.lastPathComponent, default: []].append(film.lastPathComponent) }
            }
            // Còn file chưa chuyển được thì để lại, lần mở sau thử tiếp.
            if (try? files.contentsOfDirectory(atPath: film.path(percentEncoded: false)))?.isEmpty == true { try? files.removeItem(at: film) }
        }
        keepNotes()
    }

    private static func free(_ name: String) -> URL {
        let base = (name as NSString).deletingPathExtension, ext = (name as NSString).pathExtension
        var file = folder.appending(path: name), n = 2
        while FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) {
            file = folder.appending(path: "\(base) (\(n)).\(ext)")
            n += 1
        }
        return file
    }

    private static func date(_ url: URL) -> Date {
        (try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))[.modificationDate] as? Date) ?? .distantPast
    }

    /// Mọi file trong thư mục, mới nhất đứng trước.
    static func all() -> [URL] {
        bringOld()
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        return files.filter { kinds.contains($0.pathExtension.lowercased()) }.map { ($0, date($0)) }.sorted { $0.1 > $1.1 }.map(\.0)
    }

    /// Phụ đề của một phim: đã tải hay đã chọn cho phim này đứng trước, rồi tới file cùng mã phim hoặc cùng tên, tiếng Việt trước.
    static func list(_ item: PlayItem) -> [URL] {
        let film = mark(item)
        let mine = all().filter { fits($0.lastPathComponent, notes[$0.lastPathComponent] ?? [], film, item.name, isLocal: item.source == .local) }
        let chosen = mine.filter { notes[$0.lastPathComponent]?.contains(film) == true }
        let rest = mine.filter { !chosen.contains($0) }
        return chosen + rest.filter { isVietnamese($0.lastPathComponent) } + rest.filter { !isVietnamese($0.lastPathComponent) }
    }

    /// `films`: mã băm các phim đã nhận file này. Dấu "ai:" là phụ đề AI lưu từ phim nào, "web:" là phụ đề tải kèm phim web nào.
    static func fits(_ file: String, _ films: [String], _ film: String, _ title: String, isLocal: Bool = false) -> Bool {
        if films.contains(film) { return true }
        if file.contains(".dang-do.") { return false }
        if films.contains(where: { $0.hasPrefix("ai:" + film + "|") }) { return true }
        if isLocal && films.contains("web:" + (title as NSString).deletingPathExtension.lowercased()) { return true }
        if let code = MovieCode.known(title), let other = MovieCode.known(file) { return code == other }
        return films.allSatisfy { $0.contains(":") } && SubtitleMatch.belongs(file, to: title)
    }

    static func isVietnamese(_ name: String) -> Bool { name.localizedCaseInsensitiveContains("tiếng việt") || SubtitleMatch.rank(name) == 0 }

    /// "MÃ · SubtitleCat 889 · Tiếng Việt.srt" (bản Android cũng đặt tên vậy) thành "Tiếng Việt" và "SubtitleCat 889 · MÃ".
    nonisolated static func label(_ name: String) -> (title: String, detail: String) {
        let base = kinds.contains((name as NSString).pathExtension.lowercased()) ? (name as NSString).deletingPathExtension : name
        let parts = base.components(separatedBy: " · ")
        guard parts.count >= 3 else { return (base, "") }
        // Tên của các bản trước: "Tiếng Việt · 889 · tên phim".
        if parts[1].allSatisfy(\.isNumber) { return (parts[0], "SubtitleCat \(parts[1]) · " + parts[2...].joined(separator: " · ")) }
        return (parts[parts.count - 1], parts[1..<(parts.count - 1)].joined(separator: " · ") + " · " + parts[0])
    }

    /// Bỏ ký tự không đặt tên file được; dài quá thì cắt cho vừa.
    private static func safe(_ name: String) -> String {
        var clean = String(name.map { "/:\\\n\r".contains($0) ? "-" : $0 }).trimmingCharacters(in: .whitespaces)
        while clean.hasPrefix(".") { clean.removeFirst() }
        // iPhone ghi tên file với dấu tách rời, chữ Việt dài thêm gần nửa, mà mỗi tên chỉ được 255 byte.
        func size(_ text: String) -> Int { text.decomposedStringWithCanonicalMapping.utf8.count }
        if size(clean) > 200 {
            // Cắt ở giữa: phần cuối có ".goc", ".vi", số bản, tiếng gì, mất đi thì hai file thành trùng tên.
            var tail = clean
            while size(tail) > 60 { tail.removeFirst() }
            let room = 200 - 3 - size(tail)
            while size(clean) > room { clean.removeLast() }
            clean += "…" + tail
        }
        return clean.trimmingCharacters(in: .whitespaces)
    }

    /// Cho phim sắp tải về: "tên phim.vi.vtt", mở phim thì nhận theo tên.
    static func saveBeside(_ data: Data, film: String, tail: String, ext: String) throws -> URL {
        bringOld()
        try makeFolder()
        let file = free(safe(film + "." + tail) + "." + ext)
        try data.write(to: file, options: .atomic)
        notes[file.lastPathComponent] = ["web:" + film.lowercased()]
        keepNotes()
        return file
    }

    /// File phụ đề AI đã lưu với tên này, của đúng phim và đúng nguồn chữ này.
    private static func kept(_ name: String, _ owner: String) -> URL? {
        let base = safe(name)
        return notes.filter { $0.value.contains(owner) && ($0.key == base + ".srt" || $0.key.hasPrefix(base + " (")) }.keys.sorted()
            .map { folder.appending(path: $0) }.first { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
    }

    /// Phụ đề AI anh lưu lúc đang xem: bấm lại thì ghi đè bản của chính phim này, không đụng file của phim khác hay file anh tự chép vào.
    /// `source`: bản dịch của file phụ đề nào. `draft`: tên bản dở, có bản đủ rồi thì bỏ.
    @discardableResult
    static func keep(_ data: Data, name: String, for item: PlayItem, source: String = "", draft: String? = nil) throws -> URL {
        bringOld()
        try makeFolder()
        let owner = "ai:" + mark(item) + "|" + source
        let file = kept(name, owner) ?? free(safe(name) + ".srt")
        try data.write(to: file, options: .atomic)
        if notes[file.lastPathComponent]?.contains(owner) != true {
            notes[file.lastPathComponent] = [owner]
            keepNotes()
        }
        if let draft, let old = kept(draft, owner) { try? remove(old) }
        return file
    }

    static func save(_ data: Data, name: String, ext: String = "srt", for item: PlayItem) throws -> URL {
        bringOld()
        try makeFolder()
        let clean = safe(name), film = mark(item), full = (clean.isEmpty ? "Phụ đề" : clean) + "." + ext
        var file = folder.appending(path: full)
        // Cùng tên mà khác nội dung, lại là của phim khác: đặt tên khác, đừng đè.
        if let had = try? Data(contentsOf: file), had != data, notes[full]?.contains(film) != true { file = free(full) }
        try data.write(to: file, options: .atomic)
        tie(file, to: item)
        return file
    }

    /// Anh chọn file này cho phim: lần sau mở phim là có, đứng đầu.
    static func tie(_ file: URL, to item: PlayItem) {
        let film = mark(item), name = file.lastPathComponent
        if notes[name]?.contains(film) != true {
            notes[name, default: []].append(film)
            keepNotes()
        }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path(percentEncoded: false))
    }

    static func rename(_ file: URL, to name: String) throws -> URL {
        let clean = safe(name)
        guard !clean.isEmpty else { throw NasError("Anh gõ tên mới cho file.") }
        let to = folder.appending(path: clean + "." + file.pathExtension)
        guard to.lastPathComponent != file.lastPathComponent else { return file }
        let onlyCase = to.lastPathComponent.lowercased() == file.lastPathComponent.lowercased()
        guard onlyCase || !FileManager.default.fileExists(atPath: to.path(percentEncoded: false)) else { throw NasError("Đã có file tên này rồi.") }
        try FileManager.default.moveItem(at: file, to: to)
        notes[to.lastPathComponent] = notes.removeValue(forKey: file.lastPathComponent)
        keepNotes()
        SubtitleOffset.moved(from: "|saved:" + file.lastPathComponent, to: "|saved:" + to.lastPathComponent)
        return to
    }

    static func remove(_ file: URL) throws {
        try FileManager.default.removeItem(at: file)
        if notes.removeValue(forKey: file.lastPathComponent) != nil { keepNotes() }
    }
}

/// Danh sách mọi file phụ đề. Mở từ trình phát thì chạm là dùng cho phim đang xem; mở từ Cài đặt thì chạm là xem chữ.
struct SubtitleFolderScreen: View {
    var model: PlayerModel?
    var close: () -> Void = {}

    @State private var files: [URL] = []
    @State private var filter = ""
    @State private var reading: Page?
    @State private var renaming: URL?
    @State private var newName = ""
    @State private var removing: URL?
    @State private var error: String?

    private struct Page: Identifiable {
        let file: URL
        var id: URL { file }
    }

    private var found: [URL] {
        let words = filter.trimmingCharacters(in: .whitespaces)
        return words.isEmpty ? files : files.filter { $0.lastPathComponent.localizedStandardContains(words) }
    }

    var body: some View {
        List {
            Section {
                ForEach(found, id: \.self) { file in
                    let name = SavedSubtitles.label(file.lastPathComponent)
                    HStack(spacing: 4) {
                        Button { tap(file) } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(name.title).lineLimit(2)
                                if !name.detail.isEmpty { Text(name.detail).font(.footnote).foregroundStyle(Palette.textMuted).lineLimit(2) }
                            }
                            .secret()
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        Menu { actions(file) } label: {
                            Image(systemName: "ellipsis").foregroundStyle(Palette.textMuted).frame(width: 44, height: 48).contentShape(Rectangle())
                        }
                        .accessibilityLabel("Việc khác với file này")
                    }
                    .buttonStyle(.plain)
                    .contextMenu { actions(file) }
                    .swipeActions { Button("Xoá") { removing = file }.tint(.red) }
                }
            } footer: {
                Text(files.isEmpty ? "Chưa có file nào. Phụ đề tải từ SubtitleCat sẽ nằm ở đây." : SavedSubtitles.shown)
            }
            .listRowBackground(Palette.surface)
            .listRowSeparatorTint(Palette.border)
            if model != nil {
                Section { Button("Chọn file ở nơi khác…", systemImage: "folder", action: bring).frame(minHeight: 44) }
                    .listRowBackground(Palette.surface)
            }
        }
        .searchable(text: $filter, prompt: "Lọc theo tên (\(files.count) file)")
        .tint(Palette.tabActive)
        .foregroundStyle(Palette.text)
        .scrollContentBackground(.hidden)
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("Thư mục phụ đề")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { files = SavedSubtitles.all() }
        .sheet(item: $reading) { SubtitleTextPage(file: $0.file) }
        .alert("Đổi tên", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }), presenting: renaming) { file in
            TextField("Tên mới", text: $newName)
            Button("Đổi") {
                attempt {
                    let to = try SavedSubtitles.rename(file, to: newName)
                    model?.subtitles.renamed(file, to)
                }
            }
            Button("Huỷ", role: .cancel) {}
        }
        .asksToDelete($removing, title: { _ in "Xoá file phụ đề này?" }, message: { Privacy.shared.isOn ? "" : $0.lastPathComponent }) { file in
            attempt {
                try SavedSubtitles.remove(file)
                model?.subtitles.forget(file)
            }
        }
        .alert("Chưa làm được", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("Đóng", role: .cancel) {}
        } message: { Text(error ?? "") }
    }

    private func bring() {
        Task {
            guard let model, let file = await FilePicker.pick().first else { return }
            defer { try? FileManager.default.removeItem(at: file) }
            attempt {
                let ext = file.pathExtension.lowercased()
                guard SavedSubtitles.kinds.contains(ext) else { throw NasError("App chỉ nhận file .srt, .ass, .ssa, .vtt.") }
                guard let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= SubtitleFile.maxBytes else { throw NasError("File quá lớn, không phải phụ đề.") }
                try model.subtitles.add(Data(contentsOf: file), name: file.deletingPathExtension().lastPathComponent, ext: ext, for: model.item)
                close()
            }
        }
    }

    @ViewBuilder private func actions(_ file: URL) -> some View {
        Button("Xem chữ", systemImage: "doc.text") { reading = Page(file: file) }
        Button("Đổi tên", systemImage: "pencil") {
            newName = file.deletingPathExtension().lastPathComponent
            renaming = file
        }
        ShareLink(item: file) { Label("Gửi", systemImage: "square.and.arrow.up") }
        Button("Xoá", systemImage: "trash", role: .destructive) { removing = file }
    }

    private func tap(_ file: URL) {
        guard let model else { return reading = Page(file: file) }
        model.subtitles.use(file, for: model.item)
        close()
    }

    private func attempt(_ job: () throws -> Void) {
        do { try job() } catch { self.error = errorText(error) ?? "Có lỗi, anh thử lại nhé." }
        files = SavedSubtitles.all()
    }
}

/// Thư mục phụ đề mở trong trình phát.
struct SubtitleFolderSheet: View {
    let model: PlayerModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SubtitleFolderScreen(model: model) { dismiss() }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Đóng") { dismiss() } } }
                .toolbarBackground(Palette.background, for: .navigationBar)
        }
        .tint(Palette.tabActive)
    }
}

private struct SubtitleTextPage: View {
    let file: URL
    @Environment(\.dismiss) private var dismiss
    @State private var text: String?

    var body: some View {
        NavigationStack {
            Group {
                if let text { TextPage(text: text).secret() } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle(Privacy.shared.isOn ? "" : file.lastPathComponent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } } }
        }
        .tint(Palette.tabActive)
        .task {
            let file = file
            text = await Task.detached { (try? Data(contentsOf: file)).map(SubtitleFile.decode) ?? "Không đọc được file này." }.value
        }
    }
}
