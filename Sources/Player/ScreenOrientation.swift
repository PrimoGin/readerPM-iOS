import UIKit

/// Chiều màn hình được phép. Trình phát tự đổi theo phim.
@MainActor
enum ScreenOrientation {
    private(set) static var mask: UIInterfaceOrientationMask = .portrait
    /// Chiều khi không mở phim: đứng dọc, riêng trình duyệt được xoay tự do (cả lúc trang phóng video toàn màn hình).
    private(set) static var base: UIInterfaceOrientationMask = .portrait

    static func setBase(_ new: UIInterfaceOrientationMask) {
        base = new
        set(new)
    }

    private static var scenes: [UIWindowScene] {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    }

    static var isUpright: Bool { scenes.first?.interfaceOrientation.isPortrait ?? true }

    static func set(_ new: UIInterfaceOrientationMask) {
        mask = new
        for scene in scenes {
            for window in scene.windows {
                var controller = window.rootViewController
                while let c = controller {
                    c.setNeedsUpdateOfSupportedInterfaceOrientations()
                    controller = c.presentedViewController
                }
            }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: new)) { _ in }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        ScreenOrientation.mask
    }
}
