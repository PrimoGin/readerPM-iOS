import SwiftUI

@main
struct ReaderPMApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() {
        CrashLog.start()
        LocalFiles.keepVisible()
        LocalFiles.emptyBin()
        GlassBar.clearSystemBar()
        Task { await AppleSpeech.load() }
        #if DEBUG
        // Bài thử cố ý cho app văng để xem có ghi lại được không.
        if CommandLine.arguments.contains("--vang") { fatalError("bài thử") }
        if CommandLine.arguments.contains("--vang-objc") { NSException(name: .genericException, reason: "bài thử", userInfo: nil).raise() }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if CommandLine.arguments.contains("--selftest") { SelfTestView() } else if CommandLine.arguments.contains("--net") { NavigationStack { NetworkSettings() }.wears(.dark) } else { Dressed() }
            #else
            Dressed()
            #endif
        }
    }
}

private struct Dressed: View {
    /// Chỉ để vẽ lại khi đổi lựa chọn trong Cài đặt.
    @AppStorage(Appearance.key) private var picked = 0

    var body: some View {
        let _ = picked
        RootView().wears(.picked)
    }
}
