import SwiftUI
import WebKit

/// Bài viết đã lọc khỏi trang, bằng Readability của Mozilla (bộ Firefox dùng cho chế độ đọc).
struct ReaderArticle: Identifiable {
    let id = UUID()
    let title: String
    let byline: String
    let html: String
    let page: URL
    /// Bài của thẻ riêng tư: ảnh cũng tải bằng kho riêng tư.
    let isPrivate: Bool

    static let script: String = {
        guard let file = Bundle.main.url(forResource: "Readability", withExtension: "js"),
              let library = try? String(contentsOf: file, encoding: .utf8) else { return "" }
        return """
        (function(){var module={exports:{}};
        \(library)
        try{var a=new Readability(document.cloneNode(true),{charThreshold:200}).parse();
        if(!a||!a.content||(a.textContent||'').trim().length<200)return null;
        return {title:a.title||document.title||'',byline:a.byline||a.siteName||'',html:a.content};}catch(e){return null;}})()
        """
    }()

    init?(_ body: Any?, page: URL, isPrivate: Bool) {
        guard let info = body as? JSONMap, !info.text("html").isEmpty else { return nil }
        title = info.text("title")
        byline = info.text("byline")
        html = info.text("html")
        self.page = page
        self.isPrivate = isPrivate
    }

    fileprivate func document(size: Int) -> String {
        func clean(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        }
        return """
        <!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
        <style>:root{color-scheme:light dark;--nen:#130D0C;--chu:#FFF3DC;--phu:#CDB9A8;--bam:#FF9086;--o:#201716;--vach:#8A6C64}@media(prefers-color-scheme:light){:root{--nen:#FFF3DC;--chu:#1A0E0C;--phu:#6A5247;--bam:#AD3634;--o:#FFFCF5;--vach:#9A7F6E}}body{margin:0;padding:20px 20px 60px;background:var(--nen);color:var(--chu);font:\(size)px/1.7 ui-serif,Georgia,serif;overflow-wrap:break-word}
        h1{font:700 1.45em/1.3 -apple-system,sans-serif;margin:0 0 .3em}.by{font:.8em -apple-system,sans-serif;color:var(--phu);margin:0 0 1.6em}
        h2,h3,h4{font-family:-apple-system,sans-serif;line-height:1.35}a{color:var(--bam)}img,video,iframe,table{max-width:100%;height:auto}
        pre{overflow:auto;background:var(--o);padding:12px;border-radius:10px;font-size:.85em}blockquote{margin:1em 0;padding-left:14px;border-left:3px solid var(--vach);color:var(--phu)}
        figure{margin:1.2em 0}figcaption{font-size:.8em;color:var(--phu)}</style></head>
        <body><h1>\(clean(title))</h1><p class="by">\(clean(byline.isEmpty ? WebAddress.host(page.absoluteString) : byline))</p>\(html)</body></html>
        """
    }
}

/// Chế độ đọc: chỉ chữ và ảnh của bài, đổi cỡ chữ được.
struct ReaderScreen: View {
    let article: ReaderArticle
    let open: (URL) -> Void
    @AppStorage("reader.size") private var size = 18
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ReaderPage(article: article, size: size) { link in
                dismiss()
                open(link)
            }
            .ignoresSafeArea(edges: .bottom)
            .background(Palette.background)
            .navigationTitle("Chế độ đọc")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Palette.tabBar, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button("Chữ nhỏ hơn", systemImage: "textformat.size.smaller") { size = max(13, size - 1) }
                    Button("Chữ to hơn", systemImage: "textformat.size.larger") { size = min(32, size + 1) }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } }
            }
        }
        .tint(Palette.tabActive)
    }
}

private struct ReaderPage: UIViewRepresentable {
    let article: ReaderArticle
    let size: Int
    let open: (URL) -> Void

    func makeCoordinator() -> Guard { Guard(open) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        // Bài lấy từ trang lạ: không cho mã nào chạy.
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        if article.isPrivate { config.websiteDataStore = PrivateStore.current ?? .nonPersistent() }
        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = UIColor(Palette.background)
        web.navigationDelegate = context.coordinator
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        guard context.coordinator.shown != size else { return }
        let isOpen = context.coordinator.shown > 0
        context.coordinator.shown = size
        // Đổi cỡ chữ tại chỗ, không mở lại bài, để khỏi mất chỗ đang đọc.
        if isOpen { return web.evaluateJavaScript("document.body.style.fontSize='\(size)px'", completionHandler: nil) }
        web.loadHTMLString(article.document(size: size), baseURL: article.page)
    }

    final class Guard: NSObject, WKNavigationDelegate {
        var shown = 0
        private let open: (URL) -> Void
        init(_ open: @escaping (URL) -> Void) { self.open = open }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard action.navigationType == .linkActivated else { return .allow }
            if let link = action.request.url, link.scheme?.hasPrefix("http") == true { open(link) }
            return .cancel
        }
    }
}
