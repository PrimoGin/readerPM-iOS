import SwiftUI

@main
struct ReaderPMApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if CommandLine.arguments.contains("--selftest") { SelfTestView() } else if CommandLine.arguments.contains("--net") { NavigationStack { NetworkSettings() }.preferredColorScheme(.dark) } else { RootView().preferredColorScheme(.dark) }
            #else
            RootView()
                .preferredColorScheme(.dark)
            #endif
        }
    }
}
