import WebKit

/// Kho web của các thẻ riêng tư: nằm trong bộ nhớ, đóng thẻ riêng tư cuối cùng là mất hết cookie và đăng nhập.
@MainActor
enum PrivateStore {
    private(set) static var current: WKWebsiteDataStore?

    static func open() -> WKWebsiteDataStore {
        if let current { return current }
        let made = WKWebsiteDataStore.nonPersistent()
        made.proxyConfigurations = WKWebsiteDataStore.default().proxyConfigurations
        current = made
        return made
    }

    static func close() { current = nil }
}
