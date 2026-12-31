import AVKit
import UIKit

/// Cửa sổ nhỏ (PiP). iOS chỉ cho trình phát của Apple làm việc này, nên lúc thu nhỏ thì phim chuyển từ VLC sang
/// trình phát đó, phóng to lại thì về VLC đúng chỗ. Vì vậy chỉ dùng được với phim Apple đọc được (MP4, MOV, HLS).
@MainActor
final class FloatingWindow: NSObject {
    /// Đóng cửa sổ nhỏ: chỗ đang xem (mili giây), và anh có bấm quay lại app không.
    var onEnd: ((Int64, Bool) -> Void)?

    /// Phim trong cửa sổ nhỏ chạy hết.
    var onFinish: (() -> Void)?

    private let player = AVPlayer()
    private var endWatch: NSObjectProtocol?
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
        // WebDAV: tên đăng nhập nằm trong địa chỉ, chuyển ra header.
        let headers = link.httpHeaders
        return AVURLAsset(url: link.plainURL, options: headers.isEmpty ? nil : ["AVURLAssetHTTPHeaderFieldsKey": headers])
    }

    /// Mở phim ở chỗ đang xem rồi thu nhỏ. `cover` là khung hình của trình phát, đang hiện trên màn hình.
    func start(_ links: [PlayLink], at position: Int64, rate: Float, over cover: UIView) async throws {
        guard Self.isSupported else { throw NasError("iPhone này không cho mở cửa sổ nhỏ.") }
        guard await load(links) else {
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

    /// Mở link đầu tiên mà trình phát của Apple đọc được.
    private func load(_ links: [PlayLink]) async -> Bool {
        for link in links {
            guard let asset = Self.asset(for: link), (try? await asset.load(.isPlayable)) == true else { continue }
            let item = AVPlayerItem(asset: asset)
            if let endWatch { NotificationCenter.default.removeObserver(endWatch) }
            endWatch = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.onFinish?() }
            }
            player.replaceCurrentItem(with: item)
            return true
        }
        return false
    }

    /// Sang phim khác ngay trong cửa sổ đang mở.
    func change(to links: [PlayLink], at position: Int64, rate: Float) async throws {
        guard await load(links) else { throw NasError("Phim này chưa mở được cửa sổ nhỏ.") }
        if position > 0 { await player.seek(to: CMTime(value: position, timescale: 1000)) }
        player.defaultRate = rate
        player.play()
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

    var isPlaying: Bool { player.timeControlStatus != .paused }
    func play() { player.play() }
    func pause() { player.pause() }
    func seek(to place: Int64) { player.seek(to: CMTime(value: max(0, place), timescale: 1000)) }

    var position: Int64 {
        let seconds = player.currentTime().seconds
        return seconds.isFinite ? Int64(seconds * 1000) : 0
    }

    /// Dài bao nhiêu mili giây; 0 khi chưa biết.
    var duration: Int64 {
        guard let seconds = player.currentItem?.duration.seconds, seconds.isFinite else { return 0 }
        return Int64(seconds * 1000)
    }

    private func clean() {
        if let endWatch { NotificationCenter.default.removeObserver(endWatch) }
        endWatch = nil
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
