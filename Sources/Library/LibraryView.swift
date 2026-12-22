import SwiftUI

/// Nguồn phim trên màn Thư viện.
enum LibrarySource: String, CaseIterable, Identifiable {
    case pikPak = "PikPak"
    case nas = "NAS"
    case telegram = "Telegram"
    case local = "Trên máy"

    var id: String { rawValue }
}

struct LibraryView: View {
    @Environment(PikPakModel.self) private var pikpak
    @Environment(Catalog.self) private var catalog
    @Environment(Playback.self) private var playback
    @AppStorage("library.source") private var source = LibrarySource.pikPak
    @State private var path: [FolderPlace] = []
    @State private var root = FolderLoader(.pikPak(id: ""))

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    sourcePicker
                    content
                }
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                guard source == .pikPak, pikpak.isLoggedIn else { return }
                await Task { await root.load(from: catalog) }.value
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("Thư viện")
            .toolbarBackground(Palette.background, for: .navigationBar)
            .navigationDestination(for: FolderPlace.self) { FolderScreen(place: $0) }
        }
        .onChange(of: pikpak.isLoggedIn) {
            path = []
            root.reset()
        }
    }

    @ViewBuilder private var content: some View {
        switch source {
        case .pikPak:
            if pikpak.isLoggedIn {
                if let warning = pikpak.storageWarning {
                    Text("\(warning). Mở lại app anh sẽ phải đăng nhập lại.")
                        .font(.footnote)
                        .foregroundStyle(Palette.tabActive)
                        .padding(.horizontal, 20)
                        .padding(.top, 14)
                }
                if let entry = playback.history.latest(.pikPak) { ContinueCard(entry: entry) }
                FolderContent(title: "Thư mục của anh", loader: root)
            } else {
                PikPakLoginForm()
            }
        case .nas:
            if let entry = playback.history.latest(.nas) { ContinueCard(entry: entry) }
            NasList(opens: true)
                .padding(.horizontal, 16)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
                .padding(.horizontal, 16)
                .padding(.top, 18)
        case .telegram, .local:
            ContentUnavailableView(
                "Chưa có",
                systemImage: "externaldrive",
                description: Text("Nguồn này sẽ được nối ở bước sau.")
            )
            .foregroundStyle(Palette.textMuted)
            .padding(.top, 40)
        }
    }

    private var sourcePicker: some View {
        HStack(spacing: 2) {
            ForEach(LibrarySource.allCases) { item in
                Button {
                    source = item
                } label: {
                    Text(item.rawValue)
                        .font(.subheadline.weight(source == item ? .semibold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(
                            source == item ? Palette.accentButton : Palette.surface,
                            in: RoundedRectangle(cornerRadius: 12)
                        )
                        .foregroundStyle(source == item ? Color.white : Palette.textMuted)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(source == item ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }
}

/// Thẻ "Tiếp tục xem": phim xem dở gần nhất. Giữ tay vào thẻ để bỏ.
private struct ContinueCard: View {
    let entry: WatchHistory.Entry
    @Environment(Playback.self) private var playback

    var body: some View {
        Button {
            playback.play(entry.item)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "play.fill")
                    .font(.system(size: 22))
                    .frame(width: 88, height: 66)
                    .background(Palette.thumb, in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Tiếp tục xem").font(.caption).foregroundStyle(Palette.textMuted)
                    Text(entry.item.name).font(.headline).lineLimit(1).truncationMode(.middle)
                    if entry.duration > entry.position {
                        Text("Còn " + PikPakFile.durationText((entry.duration - entry.position) / 1000))
                            .font(.caption)
                            .foregroundStyle(Palette.textMuted)
                    }
                    ProgressView(value: entry.progress).tint(Palette.accent).padding(.top, 4)
                }
            }
            .foregroundStyle(Palette.text)
            .padding(14)
            .background(Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 20))
            .contentShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Bỏ khỏi Tiếp tục xem", systemImage: "xmark", role: .destructive) {
                playback.history.remove(entry.id)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
    }
}
