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
    @State private var path = NavigationPath()
    @State private var index = SearchIndex()
    @State private var adds = false
    @State private var root = FolderLoader(.pikPak(id: ""))
    @State private var local = FolderLoader(.local(path: ""))

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    sourcePicker
                    LibraryShortcuts(source: source, canPick: canSearch)
                    content
                }
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                if source == .pikPak && pikpak.isLoggedIn {
                    await Task { await root.load(from: catalog) }.value
                } else if source == .local {
                    await Task { await local.load(from: catalog) }.value
                }
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("Thư viện")
            .toolbarBackground(Palette.background, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    PrivacyButton()
                    if source == .pikPak && pikpak.isLoggedIn {
                        Button("Thêm link vào PikPak", systemImage: "plus") { adds = true }
                    }
                    if canSearch {
                        Button("Tìm kiếm", systemImage: "magnifyingglass") { path.append(SearchRoute(source: source)) }
                    }
                }
            }
            .navigationDestination(for: FolderPlace.self) { FolderScreen(place: $0) }
            .navigationDestination(for: ShareListRoute.self) { _ in ShareListScreen() }
            .navigationDestination(for: TelegramPlace.self) { TelegramScreen(place: $0) }
            .navigationDestination(for: MyListRoute.self) { _ in MyListScreen() }
            .navigationDestination(for: PickRoute.self) { PickDeck(source: $0.source, index: index) }
            .navigationDestination(for: SearchRoute.self) { SearchScreen(source: $0.source, index: index) }
        }
        .environment(\.goTelegram) { path.append($0) }
        .sheet(isPresented: $adds) {
            AddLinksSheet {
                index.stop()
                Task { await root.load(from: catalog) }
            }
        }
        .onChange(of: pikpak.shareToOpen, initial: true) {
            guard let id = pikpak.shareToOpen else { return }
            pikpak.shareToOpen = nil
            path.append(FolderPlace(folder: .share(id: id, parent: ""), name: ShareLinks.shared.links.first { $0.id == id }?.name ?? "Link chia sẻ"))
        }
        .onChange(of: catalog.nas.servers) { index.stop() }
        .onChange(of: pikpak.isLoggedIn) {
            path = NavigationPath()
            adds = false
            root.reset()
            index.stop()
        }
    }

    private var canSearch: Bool {
        switch source {
        case .pikPak: return pikpak.isLoggedIn
        case .nas: return !catalog.nas.servers.isEmpty
        case .local: return true
        case .telegram: return false
        }
    }

    private func recent(_ source: PlayItem.Source) -> WatchHistory.Entry? {
        Privacy.shared.hidesRecent ? nil : playback.history.latest(source)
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
                if let entry = recent(.pikPak) { ContinueCard(entry: entry) }
                ShareLinksRow()
                FolderContent(title: "Thư mục của anh", loader: root)
            } else {
                PikPakLoginForm()
            }
        case .nas:
            if let entry = recent(.nas) { ContinueCard(entry: entry) }
            NasList(opens: true)
                .padding(.horizontal, 16)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
                .padding(.horizontal, 16)
                .padding(.top, 18)
        case .local:
            if let entry = [recent(.local), recent(.linked)].compactMap({ $0 }).max(by: { $0.updated < $1.updated }) {
                ContinueCard(entry: entry)
            }
            LocalView(loader: local)
        case .telegram:
            if let entry = recent(.telegram) { ContinueCard(entry: entry) }
            TelegramHome()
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
                    Text(entry.item.name).font(.headline).lineLimit(1).truncationMode(.middle).secret()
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
