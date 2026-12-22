import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            LibraryView()
                .tabItem { Label("Thư viện", systemImage: "books.vertical") }

            ComingSoonView(title: "Trình duyệt", note: "Trình duyệt bắt link sẽ có ở giai đoạn 2.")
                .tabItem { Label("Trình duyệt", systemImage: "globe") }

            ComingSoonView(title: "Tải về", note: "Danh sách tải về sẽ có ở giai đoạn 2.")
                .tabItem { Label("Tải về", systemImage: "arrow.down.circle") }

            ComingSoonView(title: "Cài đặt", note: "Cài đặt sẽ được thêm dần theo từng giai đoạn.")
                .tabItem { Label("Cài đặt", systemImage: "gearshape") }
        }
        .tint(Palette.tabActive)
        .toolbarBackground(Palette.tabBar, for: .tabBar)
    }
}

/// Màn giữ chỗ cho các tab chưa làm.
struct ComingSoonView: View {
    let title: String
    let note: String

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.background.ignoresSafeArea()
                ContentUnavailableView(title, systemImage: "hammer", description: Text(note))
                    .foregroundStyle(Palette.textMuted)
            }
            .navigationTitle(title)
            .toolbarBackground(Palette.background, for: .navigationBar)
        }
    }
}
