import PhotosUI
import SwiftUI

/// Tab "Trên máy" của Thư viện.
struct LocalView: View {
    let loader: FolderLoader

    @Environment(Catalog.self) private var catalog
    @Environment(\.scenePhase) private var scenePhase
    @State private var picksFiles = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button { picksFiles = true } label: { action("Chọn từ Tệp", icon: "folder") }
                PhotosPicker(selection: $photos, matching: .videos, preferredItemEncoding: .current) { action("Chọn từ Ảnh", icon: "photo") }
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .padding(.horizontal, 16)
            .padding(.top, 18)

            if busy {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Đang chép vào máy…").font(.subheadline).foregroundStyle(Palette.textMuted)
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
            }
            if let error {
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(Palette.tabActive)
                    .padding(.horizontal, 20)
                    .padding(.top, 14)
            }

            FolderContent(title: "Trong iPhone", loader: loader)

            Text("Phim nằm trong thư mục readerPM của app Tệp. Anh cũng có thể chép thẳng vào đó, hoặc giữ tay vào một phim ở đây để xoá.")
                .font(.footnote)
                .foregroundStyle(Palette.textMuted)
                .padding(.horizontal, 20)
                .padding(.top, 14)
        }
        .fileImporter(isPresented: $picksFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            switch result {
            case let .success(files): copy { try await LocalFiles.bringIn(files) }
            case let .failure(problem): error = problem.localizedDescription
            }
        }
        .onChange(of: photos) {
            guard !photos.isEmpty else { return }
            let chosen = photos
            photos = []
            copy {
                for item in chosen { _ = try await item.loadTransferable(type: PickedVideo.self) }
            }
        }
        .onChange(of: scenePhase) {
            // Có thể anh vừa chép phim vào bằng app Tệp.
            if scenePhase == .active && !busy { Task { await loader.load(from: catalog) } }
        }
    }

    private func copy(_ work: @escaping @MainActor () async throws -> Void) {
        busy = true
        error = nil
        Task {
            do { try await work() } catch { self.error = "Chưa chép được: \(error.localizedDescription)" }
            busy = false
            await loader.load(from: catalog)
        }
    }

    private func action(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Palette.text)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
    }
}
