import QuickLook
import SwiftUI

/// Xem ảnh, đọc file chữ và mở tài liệu ngay trong Thư viện, từ mọi nguồn.
struct FileViewer: View {
    struct Subject: Identifiable {
        let entry: LibraryEntry
        /// Các ảnh cùng thư mục, để vuốt qua lại.
        let pictures: [LibraryEntry]
        var id: String { entry.id }
    }

    enum Kind { case picture, text, document }

    private static let pictures: Set<String> = ["jpg", "jpeg", "png", "gif", "webp", "heic", "heif", "bmp", "tif", "tiff", "avif"]
    private static let texts: Set<String> = ["txt", "srt", "ass", "ssa", "vtt", "nfo", "log", "json", "xml", "md", "ini", "csv", "url", "yml", "yaml"]
    private static let documents: Set<String> = ["pdf", "rtf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key"]

    static func kind(of name: String) -> Kind? {
        let ext = (name as NSString).pathExtension.lowercased()
        return pictures.contains(ext) ? .picture : texts.contains(ext) ? .text : documents.contains(ext) ? .document : nil
    }

    static func subject(_ entry: LibraryEntry, in files: [LibraryEntry]) -> Subject? {
        guard !entry.isFolder, let kind = kind(of: entry.name) else { return nil }
        return Subject(entry: entry, pictures: kind == .picture ? files.filter { !$0.isFolder && self.kind(of: $0.name) == .picture } : [])
    }

    let subject: Subject
    let space: Namespace.ID
    @Environment(\.dismiss) private var dismiss
    @State private var shown = ""

    var body: some View {
        Group {
            if subject.pictures.isEmpty { document } else { album }
        }
        .tint(Palette.tabActive)
        .grows(from: shown.isEmpty ? subject.entry.id : shown, in: space)
        .onAppear { if shown.isEmpty { shown = subject.entry.id } }
    }

    private var document: some View {
        NavigationStack {
            DocumentPage(entry: subject.entry, isText: Self.kind(of: subject.entry.name) == .text)
                .background(Palette.background.ignoresSafeArea())
                .navigationTitle(Privacy.shared.isOn ? "" : subject.entry.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(Palette.tabBar, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } } }
        }
    }

    /// Ảnh phủ kín màn hình, tên và số thứ tự nằm dưới cùng.
    private var album: some View {
        TabView(selection: $shown) {
            ForEach(subject.pictures) { PicturePage(entry: $0, isShown: shown == $0.id).tag($0.id) }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .ignoresSafeArea()
        .background(Color.black.ignoresSafeArea())
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).frame(width: 46, height: 46).background(.black.opacity(0.5), in: Circle()).contentShape(Circle())
            }
            .buttonStyle(PressIn(scale: 0.9))
            .padding(.trailing, 14)
            .padding(.top, 8)
            .accessibilityLabel("Đóng ảnh")
        }
        .overlay(alignment: .bottom) {
            HStack(spacing: 14) {
                Text(place.map { subject.pictures[$0].name } ?? "").lineLimit(1).truncationMode(.middle).secret()
                Spacer(minLength: 0)
                if let place, subject.pictures.count > 1 { Text("\(place + 1) / \(subject.pictures.count)").monospacedDigit() }
            }
            .font(.subheadline.weight(.semibold))
            .shadow(color: .black.opacity(0.8), radius: 6)
            .padding(.horizontal, 18)
            .padding(.bottom, 10)
            .allowsHitTesting(false)
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
    }

    private var place: Int? { subject.pictures.firstIndex { $0.id == shown } }
}

private struct PicturePage: View {
    let entry: LibraryEntry
    let isShown: Bool
    @Environment(Catalog.self) private var catalog
    @State private var image: UIImage?
    @State private var error: String?

    var body: some View {
        ZStack {
            Color.black
            if let image { ZoomView(image: image).secret(30) } else if let error { Text(error).foregroundStyle(.white).padding(30) } else { ProgressView().tint(.white) }
        }
        .task(id: isShown) {
            guard isShown, image == nil else { return }
            error = nil
            do {
                let data = try await catalog.data(of: entry, limit: 80_000_000)
                let made = await Task.detached { UIImage(data: data)?.preparingForDisplay() }.value
                if let made { image = made } else { error = "iPhone không đọc được ảnh này." }
            } catch { self.error = errorText(error).map { "Chưa mở được: " + $0 } }
        }
    }
}

/// Chụm để phóng to, chạm đúp để phóng hoặc thu.
private struct ZoomView: UIViewRepresentable {
    let image: UIImage

    func makeCoordinator() -> Keeper { Keeper() }

    func makeUIView(context: Context) -> UIScrollView {
        let view = UIScrollView()
        view.delegate = context.coordinator
        view.maximumZoomScale = 6
        view.showsVerticalScrollIndicator = false
        view.showsHorizontalScrollIndicator = false
        let picture = context.coordinator.picture
        picture.contentMode = .scaleAspectFit
        picture.image = image
        picture.frame = view.bounds
        picture.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(picture)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Keeper.tapped(_:)))
        tap.numberOfTapsRequired = 2
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ view: UIScrollView, context: Context) { context.coordinator.picture.image = image }

    @MainActor
    final class Keeper: NSObject, UIScrollViewDelegate {
        let picture = UIImageView()
        func viewForZooming(in scrollView: UIScrollView) -> UIView? { picture }

        @objc func tapped(_ g: UITapGestureRecognizer) {
            guard let view = g.view as? UIScrollView else { return }
            if view.zoomScale > 1.1 { return view.setZoomScale(1, animated: true) }
            let at = g.location(in: picture), size = CGSize(width: view.bounds.width / 2.5, height: view.bounds.height / 2.5)
            view.zoom(to: CGRect(x: at.x - size.width / 2, y: at.y - size.height / 2, width: size.width, height: size.height), animated: true)
        }
    }
}

private struct DocumentPage: View {
    let entry: LibraryEntry
    let isText: Bool
    @Environment(Catalog.self) private var catalog
    @State private var text: String?
    @State private var file: URL?
    @State private var error: String?

    var body: some View {
        ZStack {
            Palette.background
            if let text { TextPage(text: text) } else if let file { QuickLookPage(file: file) } else if let error {
                Text(error).foregroundStyle(Palette.text).multilineTextAlignment(.center).padding(30)
            } else { ProgressView() }
        }
        .task {
            do {
                let data = try await catalog.data(of: entry, limit: isText ? 8_000_000 : 150_000_000)
                if isText { return text = SubtitleFile.decode(data) }
                let folder = URL.temporaryDirectory.appending(path: "xem-file")
                try? FileManager.default.removeItem(at: folder)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let place = folder.appending(path: DownloadManager.safe(entry.name))
                try data.write(to: place, options: .atomic)
                file = place
            } catch { self.error = errorText(error).map { "Chưa mở được: " + $0 } }
        }
    }
}

/// Chữ dài hàng nghìn dòng: dùng khung chữ của hệ thống, SwiftUI vẽ sẽ rất chậm.
struct TextPage: UIViewRepresentable {
    let text: String

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.backgroundColor = UIColor(Palette.background)
        view.textColor = UIColor(Palette.text)
        view.font = .preferredFont(forTextStyle: .body)
        view.adjustsFontForContentSizeCategory = true
        view.textContainerInset = UIEdgeInsets(top: 16, left: 12, bottom: 40, right: 12)
        view.text = text
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {}
}

private struct QuickLookPage: UIViewControllerRepresentable {
    let file: URL

    func makeCoordinator() -> Source { Source(file) }

    func makeUIViewController(context: Context) -> QLPreviewController {
        let view = QLPreviewController()
        view.dataSource = context.coordinator
        return view
    }

    func updateUIViewController(_ view: QLPreviewController, context: Context) {}

    final class Source: NSObject, QLPreviewControllerDataSource {
        private let file: URL
        init(_ file: URL) { self.file = file }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { file as NSURL }
    }
}
