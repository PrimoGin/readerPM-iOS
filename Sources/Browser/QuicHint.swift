import WebKit

/// Cho WebKit biết trước máy chủ nào có HTTP/3. Mạng cắt TCP theo tên trang thì ảnh, khung phim ở máy chủ phụ không vào
/// được, vì WebKit chỉ dùng HTTP/3 sau khi đã nối được TCP một lần. App chỉ xin hộ được cho trang chính, nên mở ngầm
/// một file chữ của máy chủ đó bằng HTTP/3; từ đó WebKit tự nhớ.
@MainActor
enum QuicHint {
    private static var given: [String: Date] = [:]

    /// WebKit nhớ khoảng một ngày; tính một giờ cho chắc.
    static func knows(_ host: String) -> Bool { given[host.lowercased()].map { Date().timeIntervalSince($0) < 3600 } ?? false }

    static func give(_ host: String) async -> Bool {
        guard let url = URL(string: "https://\(host)/robots.txt") else { return false }
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        let web = WKWebView(frame: .zero, configuration: config)
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        request.assumesHTTP3Capable = true
        web.load(request)
        let start = Date()
        while web.isLoading && Date().timeIntervalSince(start) < 8 { try? await Task.sleep(for: .milliseconds(100)) }
        guard web.url != nil && !web.isLoading else { return false }
        given[host.lowercased()] = Date()
        return true
    }
}

/// Báo máy chủ của file trong trang tải hỏng (ảnh, mã, kiểu chữ), mỗi máy chủ một lần.
enum LostFileScript {
    static let source = """
    (function(){var n={};addEventListener('error',function(e){var t=e.target,u=t&&(t.currentSrc||t.src||t.href);
    if(typeof u!=='string'||!/^https:/.test(u))return;var h;try{h=new URL(u).hostname}catch(x){return}
    if(h===location.hostname||n[h])return;n[h]=1;webkit.messageHandlers.lost.postMessage(h)},true)})();
    """
}
