import MediaPlayer

/// Tên phim, giờ và nút điều khiển trên màn hình khoá, Trung tâm điều khiển; nút trên tai nghe.
@MainActor
final class NowPlaying {
    private struct Shown: Equatable {
        let title: String
        let duration: Int64
        let rate: Float
        let speed: Float
    }

    private weak var model: PlayerModel?
    private var shown: Shown?
    private var place: (at: Int64, when: Date) = (0, .distantPast)
    private var tokens: [(command: MPRemoteCommand, token: Any)] = []

    func start(_ model: PlayerModel) {
        self.model = model
        let center = MPRemoteCommandCenter.shared()
        on(center.playCommand) { $0.remote(play: true) }
        on(center.pauseCommand) { $0.remote(play: false) }
        on(center.togglePlayPauseCommand) { $0.remote(play: nil) }
        center.skipForwardCommand.preferredIntervals = [10]
        center.skipBackwardCommand.preferredIntervals = [10]
        on(center.skipForwardCommand) { $0.remote(seek: $0.position + 10_000) }
        on(center.skipBackwardCommand) { $0.remote(seek: $0.position - 10_000) }
        let drag = center.changePlaybackPositionCommand
        drag.isEnabled = true
        tokens.append((drag, drag.addTarget { [weak self] event in
            guard let seconds = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else { return .commandFailed }
            Task { @MainActor in self?.model?.remote(seek: Int64(seconds * 1000)) }
            return .success
        }))
    }

    func stop() {
        for one in tokens {
            one.command.removeTarget(one.token)
            one.command.isEnabled = false
        }
        tokens = []
        shown = nil
        model = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    private func on(_ command: MPRemoteCommand, _ action: @escaping @MainActor (PlayerModel) -> Void) {
        command.isEnabled = true
        tokens.append((command, command.addTarget { [weak self] _ in
            Task { @MainActor in if let model = self?.model { action(model) } }
            return .success
        }))
    }

    /// Trình phát gọi mười lần mỗi giây; chỉ báo cho iOS khi có gì đổi, còn giờ thì iOS tự đếm.
    func update() {
        guard let model, model.duration > 0 else { return }
        let now = Shown(title: Privacy.shared.isOn ? "readerPM" : model.item.name, duration: model.duration, rate: model.isRolling ? model.speed : 0, speed: model.speed)
        let guess = place.at + Int64(Date().timeIntervalSince(place.when) * Double(shown?.rate ?? 0) * 1000)
        guard now != shown || abs(guess - model.position) > 1500 else { return }
        shown = now
        place = (model.position, Date())
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: now.title,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.video.rawValue,
            MPMediaItemPropertyPlaybackDuration: Double(now.duration) / 1000,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: Double(model.position) / 1000,
            MPNowPlayingInfoPropertyPlaybackRate: Double(now.rate),
            MPNowPlayingInfoPropertyDefaultPlaybackRate: Double(now.speed),
        ]
    }
}
