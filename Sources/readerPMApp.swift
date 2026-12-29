import SwiftUI

@main
struct ReaderPMApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() {
        CrashLog.start()
        LocalFiles.keepVisible()
        LocalFiles.emptyBin()
        GlassBar.clearSystemBar()
        #if DEBUG
        // Bài thử cố ý cho app văng để xem có ghi lại được không.
        if CommandLine.arguments.contains("--vang") { fatalError("bài thử") }
        if CommandLine.arguments.contains("--vang-objc") { NSException(name: .genericException, reason: "bài thử", userInfo: nil).raise() }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if CommandLine.arguments.contains("--kinh") { GlassSample().preferredColorScheme(.dark) } else if CommandLine.arguments.contains("--selftest") { SelfTestView() } else if CommandLine.arguments.contains("--net") { NavigationStack { NetworkSettings() }.preferredColorScheme(.dark) } else { RootView().preferredColorScheme(.dark) }
            #else
            RootView()
                .preferredColorScheme(.dark)
            #endif
        }
    }
}
