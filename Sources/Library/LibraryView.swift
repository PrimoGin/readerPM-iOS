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
    @AppStorage("library.source") private var source = LibrarySource.pikPak
    @State private var path: [PikPakFile] = []
    @State private var root = FolderLoader(folderId: "")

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
                await Task { await root.load(from: pikpak) }.value
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("Thư viện")
            .toolbarBackground(Palette.background, for: .navigationBar)
            .navigationDestination(for: PikPakFile.self) { FolderScreen(folder: $0) }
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
                FolderContent(title: "Thư mục của anh", loader: root)
            } else {
                PikPakLoginForm()
            }
        case .nas, .telegram, .local:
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
