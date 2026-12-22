import AVKit
import UIKit

/// Cửa sổ nhỏ (PiP). iOS chỉ cho trình phát của Apple làm việc này, nên lúc thu nhỏ thì phim chuyển từ VLC sang
/// trình phát đó, phóng to lại thì về VLC đúng chỗ. Vì vậy chỉ dùng được với phim Apple đọc được (MP4, MOV, HLS).
@MainActor
final class FloatingWindow: NSObject {
    /// Đóng cửa sổ nhỏ: chỗ đang xem (mili giây), và anh có bấm quay lại app không.
    var onEnd: ((Int64, Bool) -> Void)?

    private let player = AVPlayer()
    private let box = UIView()
    private let layer: AVPlayerLayer
    private var control: AVPictureInPictureController?
    private var returns = false

    static var isSupported: Bool { AVPictureInPictureController.isPictureInPictureSupported() }

    override init() {
        layer = AVPlayerLayer(player: player)
        super.init()
    }

    /// Tuỳ chọn của VLC thành header HTTP; `nil` khi link này trình phát của Apple không mở được.
    static func asset(for link: PlayLink) -> AVURLAsset? {
        guard let scheme = link.url.scheme?.lowercased() else { return nil }
        if scheme == "file" { return AVURLAsset(url: link.url) }
        guard scheme == "http" || scheme == "https" else { return nil }
        var headers: [String: String] = [:]
        for option in link.options {
            if option.hasPrefix(":http-user-agent=") { headers["User-Agent"] = String(option.dropFirst(17)) }
            if option.hasPrefix(":http-referrer=") { headers["Referer"] = String(option.dropFirst(15)) }
        }
        var url = link.url
        // WebDAV: tên đăng nhập nằm trong địa chỉ, chuyển ra header.
        if let user = url.user(percentEncoded: false), var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            let pair = user + ":" + (url.password(percentEncoded: false) ?? "")
            headers["Authorization"] = "Basic " + Data(pair.utf8).base64EncodedString()
            parts.user = nil
            parts.password = nil
            url = parts.url ?? url
        }
        return AVURLAsset(url: url, options: headers.isEmpty ? nil : ["AVURLAssetHTTPHeaderFieldsKey": headers])
    }

    /// Mở phim ở chỗ đang xem rồi thu nhỏ. `cover` là khung hình của trình phát, đang hiện trên màn hình.
    func start(_ links: [PlayLink], at position: Int64, rate: Float, over cover: UIView) async throws {
        guard Self.isSupported else { throw NasError("iPhone này không cho mở cửa sổ nhỏ.") }
        var ready = false
        for link in links {
            guard let asset = Self.asset(for: link) else { continue }
            guard (try? await asset.load(.isPlayable)) == true else { continue }
            player.replaceCurrentItem(with: AVPlayerItem(asset: asset))
            ready = true
            break
        }
        guard ready else {
            throw NasError("Phim này chưa mở được cửa sổ nhỏ. iPhone chỉ cho với phim MP4, MOV hoặc HLS, không qua SMB hay FTP.")
        }
        box.frame = cover.bounds
        box.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        box.backgroundColor = .black
        layer.frame = box.bounds
        layer.videoGravity = .resizeAspect
        box.layer.addSublayer(layer)
        cover.addSubview(box)

        guard let made = AVPictureInPictureController(playerLayer: layer) else {
            clean()
            throw NasError("iPhone không mở được cửa sổ nhỏ.")
        }
        made.delegate = self
        control = made
        await player.seek(to: CMTime(value: position, timescale: 1000), toleranceBefore: .zero, toleranceAfter: .positiveInfinity)
        player.defaultRate = rate
        player.play()
        let limit = Date().addingTimeInterval(10)
        while !made.isPictureInPicturePossible {
            if Date() > limit || player.currentItem?.status == .failed {
                clean()
                throw NasError("Phim này chưa mở được cửa sổ nhỏ.")
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        made.startPictureInPicture()
    }

    func stop() {
        control?.delegate = nil
        control?.stopPictureInPicture()
        clean()
    }

    /// Bấm nút trong trình phát để kéo phim về lại.
    func comeBack() {
        returns = true
        control?.stopPictureInPicture()
    }

    var position: Int64 {
        let seconds = player.currentTime().seconds
        return seconds.isFinite ? Int64(seconds * 1000) : 0
    }

    private func clean() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        layer.removeFromSuperlayer()
        box.removeFromSuperview()
        control = nil
    }

    private func ended() {
        let place = position
        clean()
        onEnd?(place, returns)
    }
}

extension FloatingWindow: AVPictureInPictureControllerDelegate {
    nonisolated func pictureInPictureController(
        _ controller: AVPictureInPictureController,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler done: @escaping (Bool) -> Void
    ) {
        MainActor.assumeIsolated { returns = true }
        done(true)
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        MainActor.assumeIsolated { ended() }
    }

    nonisolated func pictureInPictureController(_ controller: AVPictureInPictureController,
                                                failedToStartPictureInPictureWithError error: Error) {
        MainActor.assumeIsolated {
            returns = true
            ended()
        }
    }
}
