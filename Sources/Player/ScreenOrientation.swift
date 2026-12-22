import UIKit

/// Chiều màn hình được phép. Ngoài trình phát app luôn đứng dọc; trình phát tự đổi theo phim.
@MainActor
enum ScreenOrientation {
    private(set) static var mask: UIInterfaceOrientationMask = .portrait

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
