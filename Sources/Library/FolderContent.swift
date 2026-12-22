import Observation
import SwiftUI

enum FolderSort: String, CaseIterable, Identifiable {
    case name = "Theo tên"
    case newest = "Mới nhất trước"

    var id: String { rawValue }
}

/// Tải và giữ danh sách của một thư mục.
@MainActor
@Observable
final class FolderLoader {
    let folder: Folder
    private(set) var files: [LibraryEntry]?
    private(set) var error: String?
    private(set) var loading = false
    @ObservationIgnored private var generation = 0

    init(_ folder: Folder) { self.folder = folder }

    func load(from catalog: Catalog) async {
        generation += 1
        let mine = generation
        loading = true
        error = nil
        do {
            let result = try await catalog.list(folder)
            guard mine == generation else { return }
            files = result
        } catch {
            guard mine == generation else { return }
            self.error = errorText(error)
        }
        loading = false
    }

    func reset() {
        generation += 1
        files = nil
        error = nil
        loading = false
    }
}

/// Danh sách file trong thư mục, dùng cho cả gốc kho và thư mục con.
struct FolderContent: View {
    let title: String
    let loader: FolderLoader

    @Environment(Catalog.self) private var catalog
    @Environment(Playback.self) private var playback
    @AppStorage("pikpak.sort") private var sort = FolderSort.name

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer()
                Menu {
                    Picker("Sắp xếp", selection: $sort) {
                        ForEach(FolderSort.allCases) { Text($0.rawValue).tag($0) }
                    }
                } label: {
                    Text(sort.rawValue)
                        .font(.footnote)
                        .foregroundStyle(Palette.textMuted)
                        .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)

            if let error = loader.error {
                VStack(spacing: 12) {
                    Text(error)
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                    Button("Thử lại") { Task { await loader.load(from: catalog) } }
                        .font(.body.weight(.semibold))
                        .frame(minHeight: 44)
                        .foregroundStyle(Palette.tabActive)
                }
                .frame(maxWidth: .infinity)
                .padding(20)
            }

            if let files = loader.files {
                if files.isEmpty {
                    Text("Thư mục trống")
                        .foregroundStyle(Palette.textMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                } else {
                    rows(sorted(files))
                }
            } else if loader.loading {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.top, 60)
            }
        }
        .task {
            if loader.files == nil && !loader.loading { await loader.load(from: catalog) }
        }
    }

    private func sorted(_ files: [LibraryEntry]) -> [LibraryEntry] {
        guard sort == .newest else { return files }
        return files.sorted { a, b in
            if a.isFolder != b.isFolder { return a.isFolder }
            return a.modified > b.modified
        }
    }

    private func rows(_ files: [LibraryEntry]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(files) { file in
                if let folder = file.folder {
                    NavigationLink(value: FolderPlace(folder: folder, name: file.name)) { FileRow(file: file) }
                        .buttonStyle(.plain)
                } else if file.isVideo {
                    Button {
                        playback.play(file.playItem, siblings: files.filter(\.isVideo).map(\.playItem))
                    } label: {
                        FileRow(file: file, progress: playback.history.entries[file.playItem.id]?.progress)
                    }
                    .buttonStyle(.plain)
                } else {
                    FileRow(file: file)
                }
                if file.id != files.last?.id {
                    Divider().overlay(Palette.border)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
        .padding(.horizontal, 16)
    }
}

/// Màn một thư mục con, hoặc gốc của một NAS.
struct FolderScreen: View {
    let place: FolderPlace

    @Environment(Catalog.self) private var catalog
    @State private var loader: FolderLoader

    init(place: FolderPlace) {
        self.place = place
        _loader = State(initialValue: FolderLoader(place.folder))
    }

    var body: some View {
        ScrollView {
            FolderContent(title: loader.files.map { "\($0.count) mục" } ?? "Đang mở", loader: loader)
                .padding(.bottom, 24)
        }
        // Task riêng: danh sách vẽ lại giữa chừng không làm huỷ lần tải.
        .refreshable { await Task { await loader.load(from: catalog) }.value }
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle(place.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.background, for: .navigationBar)
    }
}

private struct FileRow: View {
    let file: LibraryEntry
    var progress: Double?

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 22))
                .foregroundStyle(file.isFolder ? Palette.accent2 : file.isVideo ? Palette.accent : Palette.textMuted)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(file.name)
                    .lineLimit(2)
                    .truncationMode(.middle)
                Text(file.detail)
                    .font(.footnote)
                    .foregroundStyle(Palette.textMuted)
                if let progress {
                    ProgressView(value: progress).tint(Palette.accent)
                }
            }
            Spacer(minLength: 0)

            if file.isFolder {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Palette.textMuted)
            }
        }
        .foregroundStyle(Palette.text)
        .padding(.vertical, 8)
        .frame(minHeight: 64)
        .contentShape(Rectangle())
    }

    private var icon: String {
        if file.isFolder { return "folder" }
        if file.isVideo { return "play.rectangle" }
        return file.isSubtitle ? "captions.bubble" : "doc"
    }
}
