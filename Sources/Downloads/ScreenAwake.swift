import UIKit

/// Giữ màn hình sáng khi còn ít nhất một nơi cần (đang xem phim, đang tải).
@MainActor
enum ScreenAwake {
    enum Reason { case player, downloads, converting, speedTest, models }

    private static var reasons = Set<Reason>()

    static func set(_ reason: Reason, _ on: Bool) {
        if on { reasons.insert(reason) } else { reasons.remove(reason) }
        UIApplication.shared.isIdleTimerDisabled = !reasons.isEmpty
    }
}
