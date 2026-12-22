import Observation
import SwiftUI

enum FolderSort: String, CaseIterable, Identifiable {
    case name = "Theo tên"
    case newest = "Mới nhất trước"

    var id: String { rawValue }
}

/// Tải và giữ danh sách của một thư mục PikPak.
@MainActor
@Observable
final class FolderLoader {
    let folderId: String
    private(set) var files: [PikPakFile]?
    private(set) var error: String?
    private(set) var loading = false
    @ObservationIgnored private var generation = 0

    init(folderId: String) { self.folderId = folderId }

    func load(from pikpak: PikPakModel) async {
        generation += 1
        let mine = generation
        loading = true
        error = nil
        do {
            let result = try await pikpak.list(folder: folderId)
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

    @Environment(PikPakModel.self) private var pikpak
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
                    Button("Thử lại") { Task { await loader.load(from: pikpak) } }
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
            if loader.files == nil && !loader.loading { await loader.load(from: pikpak) }
        }
    }

    private func sorted(_ files: [PikPakFile]) -> [PikPakFile] {
        guard sort == .newest else { return files }
        return files.sorted { a, b in
            if a.isFolder != b.isFolder { return a.isFolder }
            return a.modified > b.modified
        }
    }

    private func rows(_ files: [PikPakFile]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(files) { file in
                if file.isFolder {
                    NavigationLink(value: file) { FileRow(file: file) }
                        .buttonStyle(.plain)
                } else if file.isVideo {
                    Button {
                        playback.play(PlayItem(file), siblings: files.filter(\.isVideo).map { PlayItem($0) })
                    } label: {
                        FileRow(file: file, progress: playback.history.entries[PlayItem(file).id]?.progress)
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

/// Màn một thư mục con.
struct FolderScreen: View {
    let folder: PikPakFile

    @Environment(PikPakModel.self) private var pikpak
    @State private var loader: FolderLoader

    init(folder: PikPakFile) {
        self.folder = folder
        _loader = State(initialValue: FolderLoader(folderId: folder.id))
    }

    var body: some View {
        ScrollView {
            FolderContent(title: loader.files.map { "\($0.count) mục" } ?? "Đang mở", loader: loader)
                .padding(.bottom, 24)
        }
        // Task riêng: danh sách vẽ lại giữa chừng không làm huỷ lần tải.
        .refreshable { await Task { await loader.load(from: pikpak) }.value }
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle(folder.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.background, for: .navigationBar)
    }
}

private struct FileRow: View {
    let file: PikPakFile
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
