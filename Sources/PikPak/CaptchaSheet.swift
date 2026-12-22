import SwiftUI
import WebKit

/// Trang xác minh của PikPak. Xong thì trang chuyển tới `xlaccsdk01://...captcha_token=...`, app bắt lấy mã đó.
struct CaptchaSheet: View {
    let request: CaptchaRequest
    let finish: (String?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Xác minh PikPak").font(.title3.bold())
                Spacer()
                Button("Huỷ") { finish(nil) }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(Palette.surfaceRaised, in: Capsule())
                    .buttonStyle(.plain)
            }
            Text("PikPak muốn chắc là người thật. Anh làm theo trang bên dưới, xong là app tự đăng nhập tiếp.")
                .font(.subheadline)
                .foregroundStyle(Palette.textMuted)
            CaptchaWebView(url: request.url) { finish($0) }
                .clipShape(RoundedRectangle(cornerRadius: 18))
        }
        .foregroundStyle(Palette.text)
        .padding(16)
        .padding(.top, 8)
        .background(Palette.surface.ignoresSafeArea())
        .interactiveDismissDisabled()
        .presentationDragIndicator(.hidden)
    }
}

private struct CaptchaWebView: UIViewRepresentable {
    let url: URL
    let onToken: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onToken: onToken) }

    func makeUIView(context: Context) -> WKWebView {
        let web = WKWebView()
        web.navigationDelegate = context.coordinator
        web.load(URLRequest(url: url))
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        private let onToken: (String) -> Void
        private var done = false

        init(onToken: @escaping (String) -> Void) { self.onToken = onToken }

        /// Dùng bản async: bản có decisionHandler đổi chữ ký ở Xcode 16, lệch là WebKit lặng lẽ không gọi.
        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = navigationAction.request.url, Self.isCallback(url) else { return .allow }
            if !done, let token = Self.token(in: url) {
                done = true
                onToken(token)
            }
            return .cancel
        }

        /// Chỉ nhận mã ở địa chỉ trả về: địa chỉ của chính trang xác minh cũng có thể kèm captcha_token chưa giải.
        private static func isCallback(_ url: URL) -> Bool {
            url.scheme?.lowercased() == "xlaccsdk01" || (url.host == "xbase.cloud" && url.path == "/callback")
        }

        private static func token(in url: URL) -> String? {
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
            guard let token = items?.first(where: { $0.name == "captcha_token" })?.value, !token.isEmpty else {
                return nil
            }
            return token
        }
    }
}
