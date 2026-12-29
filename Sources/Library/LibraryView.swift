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
    @State private var wave = Wave()
    @State private var added: String?
    @State private var addsNas = false
    /// Tăng lên để `LocalView` mở bảng chọn file.
    @State private var opensFile = 0

    var body: some View {
        NavigationStack(path: $path) {
            TopScroll {
                VStack(alignment: .leading, spacing: 0) {
                    header.zIndex(1)
                    SlideTabs(items: LibrarySource.allCases, picked: $source, look: .pill) { $0.rawValue }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                    LibraryShortcuts(source: source, canPick: canSearch)
                    content
                }
                .padding(.bottom, 24)
                .environment(\.wave, wave)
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
            // Tiêu đề và nút Thêm nằm trong trang, thanh của iOS chỉ hiện ở các màn bên trong.
            .toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .top) { StatusBarShade() }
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
                added = "Đã thêm link"
                Task { await root.load(from: catalog) }
            }
        }
        .sheet(isPresented: $addsNas) { NasForm(server: NasServer(), isNew: true) }
        .onChange(of: source) { from, to in
            let all = LibrarySource.allCases
            wave.start((all.firstIndex(of: to) ?? 0) > (all.firstIndex(of: from) ?? 0) ? 1 : -1)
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

    private var header: some View {
        HStack(spacing: 2) {
            Text("Thư viện").font(.system(size: 34, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            PrivacyButton().frame(width: 44, height: 44)
            if canSearch {
                Button("Tìm kiếm", systemImage: "magnifyingglass") { path.append(SearchRoute(source: source)) }.frame(width: 44, height: 44)
            }
            MorphMenu(items: addItems, done: $added).padding(.leading, 6)
        }
        .labelStyle(.iconOnly)
        .font(.system(size: 19, weight: .medium))
        .foregroundStyle(Palette.text)
        .frame(minHeight: 52)
        .padding(.leading, 20)
        .padding(.trailing, 16)
        .padding(.top, 4)
    }

    private var addItems: [MorphMenu.Item] {
        var items: [MorphMenu.Item] = []
        if pikpak.isLoggedIn {
            items.append(.init(name: "Link vào PikPak", icon: "link") {
                source = .pikPak
                adds = true
            })
        }
        items.append(.init(name: "Mở file trên iPhone", icon: "play.rectangle") {
            source = .local
            opensFile += 1
        })
        items.append(.init(name: "Thêm NAS", icon: "externaldrive.badge.plus") {
            source = .nas
            addsNas = true
        })
        return items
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
                if let entry = recent(.pikPak) { SlideIn(index: 0) { ContinueCard(entry: entry) } }
                SlideIn(index: 1) { ShareLinksRow() }
                FolderContent(title: "Thư mục của anh", loader: root)
            } else {
                PikPakLoginForm()
            }
        case .nas:
            if let entry = recent(.nas) { SlideIn(index: 0) { ContinueCard(entry: entry) } }
            SlideIn(index: 1) {
                NasList(opens: true)
                    .padding(.horizontal, 16)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
                    .padding(.horizontal, 16)
                    .padding(.top, 18)
            }
        case .local:
            if let entry = [recent(.local), recent(.linked)].compactMap({ $0 }).max(by: { $0.updated < $1.updated }) {
                SlideIn(index: 0) { ContinueCard(entry: entry) }
            }
            LocalView(loader: local, opensFile: opensFile)
        case .telegram:
            if let entry = recent(.telegram) { SlideIn(index: 0) { ContinueCard(entry: entry) } }
            SlideIn(index: 1) { TelegramHome() }
        }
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
                    .accentPlate(in: RoundedRectangle(cornerRadius: 14))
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
        .buttonStyle(PressIn(scale: 0.985))
        .contextMenu {
            Button("Bỏ khỏi Tiếp tục xem", systemImage: "xmark", role: .destructive) {
                playback.history.remove(entry.id)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
    }
}

/// Màn không có thanh tiêu đề: phủ mờ phần giờ và pin để chữ trong danh sách cuộn lên không đè vào.
struct StatusBarShade: View {
    var body: some View {
        GeometryReader { room in
            LinearGradient(colors: [Palette.background, Palette.background.opacity(0.92), Palette.background.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: room.safeAreaInsets.top + 10)
                .offset(y: -room.safeAreaInsets.top)
        }
        .frame(height: 1)
        .allowsHitTesting(false)
    }
}
