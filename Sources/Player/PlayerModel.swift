import AVFoundation
import MediaPlayer
import Observation
import UIKit
import VLCKitSPM

enum PictureFit: String, CaseIterable, Identifiable {
    case fit = "Vừa màn hình"
    case fill = "Lấp đầy"
    case stretch = "Kéo giãn"
    case wide = "16:9"
    case classic = "4:3"

    var id: String { rawValue }
}

struct MediaTrack: Identifiable, Equatable {
    let id: Int32
    let name: String
}

/// Khung chứa hình của VLC, kèm thanh âm lượng hệ thống ẩn (iOS chỉ cho chỉnh âm lượng qua MPVolumeView).
final class PlayerSurface: UIView {
    var onResize: (() -> Void)?
    private let volumeView = MPVolumeView(frame: CGRect(x: -2000, y: -2000, width: 100, height: 40))
    private var lastSize = CGSize.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        isUserInteractionEnabled = false
        addSubview(volumeView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) không dùng") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != lastSize {
            lastSize = bounds.size
            onResize?()
        }
    }

    var volume: Float {
        get { AVAudioSession.sharedInstance().outputVolume }
        set { volumeView.subviews.compactMap { $0 as? UISlider }.first?.value = newValue }
    }
}

/// Trình phát VLC: một phim đang mở, điều khiển, xoay màn hình, nhớ chỗ xem.
@MainActor
@Observable
final class PlayerModel: NSObject, Identifiable {
    enum Level { case brightness, volume }

    static let speeds: [Float] = [0.5, 0.75, 1, 1.25, 1.5, 2]

    private(set) var item: PlayItem
    /// Ý muốn của người xem; nút đổi hình ngay, không chờ VLC.
    private(set) var isPlaying = true
    /// Đoạn đang lặp; `to` trống là mới đánh dấu đầu đoạn.
    private(set) var loop: (from: Int64, to: Int64?)?
    private(set) var isLoading = true
    private(set) var position: Int64 = 0
    private(set) var duration: Int64 = 0
    private(set) var error: String?
    private(set) var hint: String?
    private(set) var level: (kind: Level, value: Float)?
    private(set) var isHoldingFast = false
    /// Đang kéo ngang để tua: chỗ bắt đầu và chỗ sẽ tới.
    private(set) var drag: (from: Int64, to: Int64)?
    private(set) var audioTracks: [MediaTrack] = []
    private(set) var subtitleTracks: [MediaTrack] = []
    private(set) var audioTrack: Int32 = -1
    private(set) var subtitleTrack: Int32 = -1
    private(set) var speed: Float = 1
    /// Các chương ghi trong phim, khi có từ hai chương trở lên.
    private(set) var chapters: [Chapter] = []
    struct Chapter: Identifiable, Equatable {
        let id: Int
        let name: String
        let start: Int64
    }
    private(set) var fit = PictureFit.fit
    /// Giờ sẽ tự tắt.
    private(set) var sleepAt: Date?
    /// Phim đang chạy trong cửa sổ nhỏ.
    private(set) var isFloating = false
    private(set) var isPreparingFloat = false
    /// Hết phim mà còn tập sau: tập đó và số giây còn lại; `left` trống là anh đã bấm Huỷ, chỉ còn chờ anh chọn.
    private(set) var upNext: (item: PlayItem, left: Int?)?
    static let countdown = 10
    /// Đang đứng chờ phụ đề AI: đã sẵn và cần bao nhiêu mili giây.
    private(set) var waiting: (ready: Int64, need: Int64)?
    @ObservationIgnored private var waitingSince: Date?
    /// Vừa mở, vừa tua hoặc vừa bật phụ đề AI: lần tới phải xem chữ đã sẵn chưa.
    @ObservationIgnored private var checksReady = true
    private var folder: [LibraryEntry]?
    let subtitles: SubtitleModel

    @ObservationIgnored var onClose: (() -> Void)?
    @ObservationIgnored let surface = PlayerSurface(frame: .zero)

    @ObservationIgnored private let catalog: Catalog
    @ObservationIgnored private let history: WatchHistory
    @ObservationIgnored private var player: VLCMediaPlayer?
    @ObservationIgnored private var picture: UIView?
    @ObservationIgnored private var links: [PlayLink] = []
    @ObservationIgnored private var pickedAudio: Int32?
    /// Cỡ và chỗ của chữ đã đưa cho VLC, và cỡ hình của phim để đổi ra điểm ảnh.
    @ObservationIgnored private var styleInUse: [String] = []
    @ObservationIgnored private var filmSize = CGSize(width: 16, height: 9)
    /// Rãnh phải chọn lại sau khi mở lại phim để đổi cỡ chữ.
    @ObservationIgnored private var wanted: (audio: Int32?, subtitle: Int32?)?
    /// Phim đang đứng chờ phụ đề thì anh mở màn khác: quay lại thì chờ tiếp.
    @ObservationIgnored private var waitsAgain = false
    @ObservationIgnored private var linkIndex = 0
    @ObservationIgnored private var opening: Task<Void, Never>?
    @ObservationIgnored private var counting: Task<Void, Never>?
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var hintTask: Task<Void, Never>?
    @ObservationIgnored private var levelTask: Task<Void, Never>?
    @ObservationIgnored private var started = false
    /// Đóng cửa sổ nhỏ bằng dấu X: về trình phát nhưng đứng yên.
    @ObservationIgnored private var pausesOnStart = false
    @ObservationIgnored private var linkOpened = Date()
    @ObservationIgnored private var ticks = 0
    @ObservationIgnored private var lastTime: Int64 = -1
    @ObservationIgnored private var lastMove = Date.distantPast
    @ObservationIgnored private var lastSave = Date()
    @ObservationIgnored private var seekTarget: Int64?
    @ObservationIgnored private var seekDeadline = Date.distantPast
    @ObservationIgnored private var jumpSum: Int64 = 0
    @ObservationIgnored private var lastJump = Date.distantPast
    @ObservationIgnored private var turnedByHand = false
    @ObservationIgnored private var shapeDecided = false
    @ObservationIgnored private var firstBrightness: CGFloat?
    @ObservationIgnored private var closed = false
    @ObservationIgnored private var floating: FloatingWindow?
    @ObservationIgnored private var warnedSleep = false
    @ObservationIgnored private let nowPlaying = NowPlaying()
    /// Rãnh hình đã tắt để chỉ nghe tiếng lúc khoá màn hình.
    @ObservationIgnored private var hiddenPicture: Int32?

    init(item: PlayItem, folder: [LibraryEntry]?, history: WatchHistory, catalog: Catalog,
         subtitles: SubtitleModel) {
        self.item = item
        self.folder = folder
        self.subtitles = subtitles
        self.history = history
        self.catalog = catalog
        super.init()
        surface.onResize = { [weak self] in self?.applyFit() }
        subtitles.onSwitch = { [weak self] in self?.checksReady = true }
        subtitles.pikPakVoice = { [weak self] in
            guard let item = await self?.item, item.source == .pikPak, item.server == nil else { throw NasError("Chỉ dùng được cho phim trong kho PikPak của anh.") }
            return try await catalog.pikpak.run { try await $0.voice(fileId: item.fileId) }
        }
        subtitles.soundSource = { [weak self] in
            guard let self, self.links.indices.contains(self.linkIndex) else { throw NasError("phim chưa mở xong") }
            return try await self.catalog.sound(for: self.item, playing: self.links[self.linkIndex], track: self.pickedAudio,
                                                original: Options.sendsOriginal && self.subtitles.heard?.kind.isPikPak == true)
        }
    }

    // MARK: - Mở, đóng

    func begin() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        ScreenAwake.set(.player, true)
        NotificationCenter.default.addObserver(
            self, selector: #selector(audioInterrupted(_:)),
            name: AVAudioSession.interruptionNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(routeChanged(_:)), name: AVAudioSession.routeChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(cameBack), name: UIApplication.willEnterForegroundNotification, object: nil)
        nowPlaying.start(self)
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self else { return }
                self.tick()
            }
        }
        if folder == nil {
            let first = item
            Task { [weak self] in
                guard let found = try? await self?.catalog.neighbours(of: first), let self, !self.closed else { return }
                self.folder = found
                self.subtitles.open(for: self.item, folder: found)
            }
        }
        open(item, at: history.entries[item.id]?.position ?? 0)
    }

    func close() {
        guard !closed else { return }
        closed = true
        save()
        floating?.onEnd = nil
        floating?.stop()
        opening?.cancel()
        counting?.cancel()
        upNext = nil
        ticker?.cancel()
        subtitles.close()
        nowPlaying.stop()
        dropPlayer()
        if item.isHLS == true { Task { await HLSProxy.shared.close() } }
        NotificationCenter.default.removeObserver(self)
        ScreenAwake.set(.player, false)
        if let firstBrightness { UIScreen.main.brightness = firstBrightness }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        ScreenOrientation.set(ScreenOrientation.base)
        onClose?()
    }

    /// Quên phim cũ, ghi nhận phim mới; chưa mở hình.
    private func settle(_ next: PlayItem, at start: Int64) {
        opening?.cancel()
        counting?.cancel()
        upNext = nil
        dropPlayer()
        item = next
        error = nil
        isPlaying = true
        isLoading = true
        position = start
        duration = 0
        drag = nil
        audioTracks = []
        subtitleTracks = []
        chapters = []
        shapeDecided = false
        waiting = nil
        checksReady = true
        loop = nil
        pickedAudio = nil
        wanted = nil
        links = []
        subtitles.close()
        subtitles.show(at: start)
        subtitles.open(for: next, folder: folder ?? [])
    }

    private func open(_ next: PlayItem, at start: Int64) {
        settle(next, at: start)
        opening = Task {
            do {
                let found = try await catalog.links(for: next)
                guard !Task.isCancelled, !closed else { return }
                links = found
                linkIndex = 0
                startPlayer()
                if start > 0 { flash("Tiếp tục từ " + clock(start)) }
            } catch {
                guard !Task.isCancelled, !closed else { return }
                fail(errorText(error) ?? "Chưa mở được phim.")
            }
        }
    }

    private func startPlayer() {
        dropPlayer()
        let caching = Options.bufferTime
        styleInUse = SubtitleStyle.shared.options(picture: shownHeight)
        let p = VLCMediaPlayer(options: [
            "--http-reconnect", "--network-caching=\(caching)", "--audio-time-stretch", "--subsdec-encoding=UTF-8",
            "--no-sub-autodetect-file", // app tự lo phụ đề rời
        ] + styleInUse)
        // Mỗi lần phát một khung hình riêng, để VLC cũ dọn dẹp muộn không đụng khung mới.
        let view = UIView(frame: surface.bounds)
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        surface.addSubview(view)
        picture = view

        let media = VLCMedia(url: links[linkIndex].url)
        for option in links[linkIndex].options { media.addOption(option) }
        media.addOption(":network-caching=\(caching)")
        if position > 0 { media.addOption(String(format: ":start-time=%.3f", Double(position) / 1000)) }
        p.drawable = view
        p.delegate = self
        p.media = media
        started = false
        linkOpened = Date()
        lastTime = -1
        lastMove = .distantPast
        seekTarget = nil
        player = p
        p.play()
    }

    private func dropPlayer() {
        hiddenPicture = nil
        player?.delegate = nil
        player?.stop()
        player = nil
        picture?.removeFromSuperview()
        picture = nil
    }

    private func fail(_ text: String) {
        save()
        dropPlayer()
        isLoading = false
        isPlaying = false
        error = text
    }

    func retry() { open(item, at: position) }

    private func save() {
        guard started else { return }
        lastSave = Date()
        if duration > 0 && position > duration - 120_000 && position > duration / 10 * 9 { MyFilms.shared.setSeen(item, true) }
        guard item.source != .web else { return } // link trên web mau hết hạn, nhớ cũng không mở lại được
        history.record(item, position: position, duration: duration)
    }

    // MARK: - Hẹn giờ tắt

    /// `nil` là bỏ hẹn.
    func sleep(after minutes: Int?) {
        sleepAt = minutes.map { Date().addingTimeInterval(Double($0) * 60) }
        warnedSleep = false
        flash(minutes.map { "Tự tắt sau \($0) phút" } ?? "Đã bỏ hẹn giờ")
    }

    private func checkSleep(_ now: Date) -> Bool {
        guard let sleepAt else { return false }
        if now >= sleepAt {
            close()
            return true
        }
        if !warnedSleep && sleepAt.timeIntervalSince(now) < 60 {
            warnedSleep = true
            flash("Còn 1 phút nữa là tự tắt")
        }
        return false
    }

    // MARK: - Cửa sổ nhỏ

    func float() {
        guard !isFloating, !isPreparingFloat, started else { return }
        isPreparingFloat = true
        let window = FloatingWindow()
        floating = window
        // Hai trình phát cùng kêu thì nghe đôi: VLC đứng lại trong lúc chuyển.
        player?.pause()
        window.onFinish = { [weak self] in self?.floatFinished() }
        window.onEnd = { [weak self] place, returns in self?.floatEnded(at: place, returns: returns) }
        Task {
            do {
                let from = position
                // Link đang phát đứng trước, các link khác (bản PikPak đã đổi sang MP4) để dự phòng.
                let order = [links[linkIndex]] + links.enumerated().filter { $0.offset != linkIndex }.map(\.element)
                try await window.start(order, at: from, rate: speed, over: surface)
                guard !closed else { return window.stop() }
                isFloating = true
                save()
                dropPlayer()
            } catch {
                floating = nil
                if isPlaying && !closed { player?.play() }
                flash(errorText(error) ?? "Chưa mở được cửa sổ nhỏ.", seconds: 4)
            }
            isPreparingFloat = false
        }
    }

    /// Cửa sổ nhỏ đang đổi sang tập kế.
    @ObservationIgnored private var isTurning = false

    /// Hết phim trong cửa sổ nhỏ: sang tập kế ngay trong đó. Tập kế không mở được ở cửa sổ nhỏ thì đứng lại chờ anh.
    private func floatFinished() {
        guard isFloating, !isTurning, let window = floating else { return }
        history.remove(item.id)
        MyFilms.shared.setSeen(item, true)
        guard autoNext, let next = nextItem else {
            started = false
            return close()
        }
        let start = history.entries[next.id]?.position ?? 0
        isTurning = true
        // Hết tiếng là iOS có thể cho app ngủ: xin thêm ít giây để lấy link.
        let pass = UIApplication.shared.beginBackgroundTask()
        Task {
            defer {
                isTurning = false
                UIApplication.shared.endBackgroundTask(pass)
            }
            do {
                let found = try await catalog.links(for: next)
                guard !closed, floating === window else { return }
                try await window.change(to: found, at: start, rate: speed)
                guard !closed, floating === window else { return }
                settle(next, at: start)
                links = found
                linkIndex = 0
                started = true
                isLoading = false
            } catch {
                guard !closed, floating === window else { return }
                window.onEnd = nil
                window.stop()
                floating = nil
                isFloating = false
                started = false
                isPlaying = false
                isLoading = false
                upNext = (next, nil)
            }
        }
    }

    func leaveFloat() { floating?.comeBack() }

    private func floatEnded(at place: Int64, returns: Bool) {
        floating = nil
        let was = isFloating
        isFloating = false
        guard !closed, was else { return }
        position = place > 0 ? place : position
        isPlaying = true
        isLoading = true
        shapeDecided = false
        keepTracks()
        startPlayer()
        if !returns { pausesOnStart = true }
    }

    private func tick() {
        let now = Date()
        if checkSleep(now) { return }
        nowPlaying.update()
        if isFloating, let floating {
            // Đang sang tập kế: giờ của tập mới không được ghi vào tập cũ.
            if isTurning { return }
            position = max(floating.position, 0)
            if floating.duration > 0 && floating.duration != duration { duration = floating.duration }
            if now.timeIntervalSince(lastSave) > 10 { save() }
            return
        }
        guard let p = player else { return }
        if started { subtitles.follow(position, of: duration) }
        checkReady()
        let length = Int64(p.media?.length.intValue ?? 0)
        if length > 0 && length != duration { duration = length }

        let time = Int64(p.time.intValue)
        if time > 0 && time != lastTime {
            lastTime = time
            lastMove = now
            if !started {
                started = true
                p.rate = speed
                applyFit()
                if pausesOnStart {
                    pausesOnStart = false
                    pause()
                }
            }
            if let target = seekTarget, abs(time - target) < 3000 || now > seekDeadline { seekTarget = nil }
            if seekTarget == nil { position = time }
            if let loop, let to = loop.to, isPlaying, drag == nil, seekTarget == nil, position >= to {
                seek(to: loop.from)
                checksReady = false // chữ của đoạn này có rồi, đừng đứng lại chờ
            }
        }
        // Đồng hồ VLC nhảy từng quãng khoảng 0,3 giây; tính thêm phần đã trôi để phụ đề lên đúng lúc.
        if isPlaying && started {
            let drift = min(now.timeIntervalSince(lastMove), 0.6) * Double(p.rate) * 1000
            subtitles.show(at: position + (seekTarget == nil ? Int64(drift) : 0))
        }
        // Phim web chờ mãi không lên hình: thử link gốc.
        if !started && isPlaying && item.isHLS == true && linkIndex + 1 < links.count && now.timeIntervalSince(linkOpened) > 25 {
            tryNextLink()
            return
        }
        // VLC báo "đang đệm" cả lúc phát êm, nên nhìn đồng hồ phim có chạy không.
        let waiting = isPlaying && now.timeIntervalSince(lastMove) > 1.2
        if isLoading != waiting { isLoading = waiting }
        ticks += 1
        if started && ticks % 5 == 0 {
            pickWanted(p)
            refreshTracks(p)
            checkShape(p)
            if let size = Self.pictureSize(p) { filmSize = size }
            if now.timeIntervalSince(lastSave) > 10 { save() }
        }
    }

    private func stateChanged(from sender: ObjectIdentifier?) {
        guard let p = player, sender == nil || sender == ObjectIdentifier(p) else { return }
        switch p.state {
        case .error:
            tryNextLink()
        case .ended:
            if duration > 0 && position > duration / 10 * 9 {
                history.remove(item.id)
                MyFilms.shared.setSeen(item, true)
                started = false // xem hết rồi, đừng lưu lại chỗ dở
                finished()
            } else if started {
                fail("Phim dừng giữa chừng, có thể do mạng.")
            } else {
                tryNextLink()
            }
        default:
            break
        }
    }

    private func tryNextLink() {
        if linkIndex + 1 < links.count {
            linkIndex += 1
            // Chưa phát được lần nào thì rãnh đang ghi là của phim trước.
            if started { keepTracks() }
            startPlayer()
        } else {
            fail("VLC không phát được phim này.")
        }
    }

    @objc nonisolated private func audioInterrupted(_ note: Notification) {
        let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
        guard raw == AVAudioSession.InterruptionType.began.rawValue else { return }
        Task { @MainActor in self.pause() }
    }

    /// Rút tai nghe hoặc tai nghe Bluetooth ngắt: dừng phim, đừng phát ra loa ngoài.
    @objc nonisolated private func routeChanged(_ note: Notification) {
        let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
        guard raw == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
        Task { @MainActor in if !self.isFloating { self.pause() } }
    }

    @objc nonisolated private func cameBack() { Task { @MainActor in self.showPicture() } }

    // MARK: - Màn hình khoá, tai nghe

    /// Phim đang ra tiếng thật, để màn hình khoá đếm giờ đúng.
    var isRolling: Bool { isFloating ? floating?.isPlaying == true : isPlaying && !isLoading }

    /// Lệnh từ màn hình khoá, Trung tâm điều khiển hoặc nút trên tai nghe. `on` trống là đảo lại.
    func remote(play on: Bool?) {
        if isFloating, let floating { return on ?? !floating.isPlaying ? floating.play() : floating.pause() }
        if upNext != nil { return on == false ? cancelNext() : playNext() }
        if on ?? !isPlaying { if !isPlaying { resume() } } else { pause() }
    }

    func remote(seek place: Int64) {
        if isFloating { floating?.seek(to: place) } else { seek(to: place) }
    }

    /// Khoá màn hình rồi bấm phát thì chỉ nghe tiếng: iOS không cho vẽ hình lúc app nằm nền.
    private func hidePicture() {
        guard let player, hiddenPicture == nil, player.currentVideoTrackIndex != -1 else { return }
        hiddenPicture = player.currentVideoTrackIndex
        player.currentVideoTrackIndex = -1
    }

    private func showPicture() {
        guard let track = hiddenPicture else { return }
        hiddenPicture = nil
        player?.currentVideoTrackIndex = track
    }

    // MARK: - Lặp một đoạn

    func startLoop() {
        loop = (position, nil)
        flash("Đầu đoạn " + clock(position) + ". Tới cuối đoạn thì bấm Đặt cuối", seconds: 3)
    }

    func stopLoop() { loop = nil }

    /// Dời đầu đoạn tới chỗ đang xem.
    func setLoopStart() {
        guard let old = loop else { return }
        loop = (position, old.to.flatMap { $0 > position + 1000 ? $0 : nil })
    }

    func setLoopEnd() {
        guard let old = loop else { return }
        // Sát cuối phim thì lùi lại một chút, không thì hết phim trước khi kịp quay về.
        let to = duration > 0 ? min(position, duration - 1500) : position
        guard to > old.from + 1000 else { return flash("Đoạn phải dài hơn 1 giây", seconds: 2) }
        loop = (old.from, to)
        seek(to: old.from)
        checksReady = false
        flash("Đang lặp " + clock(old.from) + " đến " + clock(to), seconds: 2)
    }

    // MARK: - Chờ phụ đề AI

    /// Đứng phim tới khi có sẵn khoảng một phút chữ, sau khi mở hoặc tua. Tắt được trong Cài đặt.
    private func checkReady() {
        guard subtitles.heard != nil else {
            if waiting != nil { stopWaiting(plays: true) }
            return
        }
        guard started, checksReady || waiting != nil else { return }
        guard UserDefaults.standard.object(forKey: "ai.wait") as? Bool ?? true, subtitles.heard?.problem == nil else {
            return stopWaiting(plays: true)
        }
        // Máy chủ PikPak trả chữ theo giờ thật, đợi đủ một phút thì lâu. PikPak dịch luôn thì chữ chạy ra theo phim, chỉ cần
        // đi trước vài giây; quá 6 giây chưa có thì cứ phát, chữ tới sau vẫn hiện.
        let kind = subtitles.heard?.kind
        if kind == .pikpakVi, waiting != nil, let waitingSince, Date().timeIntervalSince(waitingSince) > 6 {
            PikPakTrace.shared.note("chờ quá 6 giây nên cho phim chạy trước")
            return stopWaiting(plays: true)
        }
        let most: Int64 = kind == .pikpakVi ? 2500 : kind == .pikpak ? 12_000 : kind?.isApple == true ? 10_000 : 60_000
        let need = duration > 0 ? min(most, max(0, duration - position - 5000)) : most
        let ready = min(need, subtitles.ready(from: position))
        if ready >= need || (kind == .pikpakVi && subtitles.heard?.hasWords(after: position) == true) {
            PikPakTrace.shared.mark(.go)
            return stopWaiting(plays: true)
        }
        if waiting == nil {
            guard isPlaying else { return }
            isPlaying = false
            isLoading = false
            player?.pause()
            waitingSince = Date()
        }
        waiting = (ready, need)
    }

    private func stopWaiting(plays: Bool) {
        checksReady = false
        guard waiting != nil else { return }
        waiting = nil
        if plays { resume() }
    }

    /// Bấm "Xem luôn", khỏi chờ.
    func skipWaiting() { stopWaiting(plays: true) }

    /// Đổi nguồn tiếng gửi lên PikPak lúc đang xem: nghe lại từ chỗ này.
    func voiceSourceChanged() { if subtitles.sourceChanged() { checksReady = true } }

    func hearFilm(_ kind: HeardFilm.Kind, language: String = "") {
        if kind != .vietnamese && language != "vi" { subtitles.translates = true }
        wanted?.subtitle = nil
        player?.currentVideoSubTitleIndex = -1
        subtitles.hear(kind, language: language)
        checksReady = true
    }

    /// Trả về true khi vừa đổi bộ nghe cho phim đang xem.
    func pick(_ kind: HeardFilm.Kind) -> Bool {
        guard subtitles.pick(kind) else { return false }
        checksReady = true
        return true
    }

    func speak(_ code: String) {
        subtitles.speak(code)
        checksReady = true
    }

    // MARK: - Điều khiển

    func togglePlay() {
        if isPlaying { pause() } else { resume() }
    }

    func pause() {
        // Phim đang đứng chờ phụ đề: thôi chờ, không thì có chữ là phim tự chạy.
        if waiting != nil {
            stopWaiting(plays: false)
            return save()
        }
        guard let player, isPlaying else { return }
        isPlaying = false
        isLoading = false
        player.pause()
        save()
    }

    /// Dừng để mở màn khác trong lúc xem. Trả về true khi đóng màn đó thì phải phát tiếp.
    func rest() -> Bool {
        waitsAgain = waiting != nil
        let goesOn = isPlaying || waitsAgain
        pause()
        return goesOn
    }

    func endRest() {
        guard !isPlaying, waiting == nil else { return }
        resume()
        checksReady = waitsAgain
        waitsAgain = false
    }

    private func resume() {
        guard let player else { return }
        waiting = nil
        checksReady = false
        isPlaying = true
        lastMove = Date()
        try? AVAudioSession.sharedInstance().setActive(true)
        if UIApplication.shared.applicationState == .background { hidePicture() }
        player.play()
    }

    func seek(to target: Int64) {
        guard let player, started else { return }
        var t = max(0, target)
        if duration > 0 { t = min(t, max(0, duration - 1000)) }
        position = t
        seekTarget = t
        seekDeadline = Date().addingTimeInterval(4)
        lastMove = Date()
        player.time = VLCTime(int: Int32(clamping: t))
        subtitles.show(at: t)
        checksReady = true
    }

    /// Kéo ngang: hết chiều ngang màn hình là 3 phút (phim ngắn hơn thì cả phim), như readerPM.
    func beginDrag() -> Bool {
        guard started, duration > 0, !isHoldingFast else { return false }
        drag = (position, position)
        return true
    }

    /// `share`: phần chiều ngang đã kéo, âm là lùi.
    func moveDrag(_ share: Double) {
        guard let from = drag?.from else { return }
        let target = from + Int64(share * Double(min(duration, 180_000)))
        drag = (from, max(0, min(target, duration - 1000)))
    }

    func endDrag(apply: Bool) {
        if apply, let drag, drag.to != drag.from { seek(to: drag.to) }
        drag = nil
    }

    /// Tua 10 giây; bấm liền tay thì số giây hiện ra cộng dồn.
    func jump(_ direction: Int64) {
        guard started else { return }
        if Date().timeIntervalSince(lastJump) > 1 || jumpSum.signum() != direction { jumpSum = 0 }
        jumpSum += direction * 10
        lastJump = Date()
        seek(to: position + direction * 10_000)
        flash("\(direction > 0 ? "+" : "−")\(abs(jumpSum)) giây · \(clock(position))")
    }

    /// Vừa tua bằng chạm đúp xong: chạm tiếp vẫn là tua, không phải ẩn hiện nút.
    var isJumping: Bool { Date().timeIntervalSince(lastJump) < 0.9 }

    func setSpeed(_ value: Float) {
        speed = value
        if !isHoldingFast { player?.rate = value }
    }

    /// Giữ màn hình: phát 2x tới khi thả tay.
    func holdFast(_ on: Bool) {
        guard on != isHoldingFast, !on || drag == nil, !on || (isPlaying && started) else { return }
        isHoldingFast = on
        player?.rate = on ? 2 : speed
        if on { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    }

    func setFit(_ value: PictureFit) {
        fit = value
        applyFit()
    }

    private func applyFit() {
        guard let player, started else { return }
        let size = surface.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        let screen = "\(Int(size.width)):\(Int(size.height))"
        var aspect: String?
        var crop: String?
        switch fit {
        case .fit: break
        case .fill: crop = screen
        case .stretch: aspect = screen
        case .wide: aspect = "16:9"
        case .classic: aspect = "4:3"
        }
        Self.withCString(aspect) { player.videoAspectRatio = $0 }
        Self.withCString(crop) { player.videoCropGeometry = $0 }
    }

    /// VLC chép lại chuỗi ngay khi nhận nên giải phóng liền được.
    private static func withCString(_ text: String?, _ use: (UnsafeMutablePointer<CChar>?) -> Void) {
        guard let text else { return use(nil) }
        let copy = strdup(text)
        use(copy)
        free(copy)
    }

    // MARK: - Tập kế

    var nextItem: PlayItem? {
        guard let films = folder?.filter(\.isVideo),
              let i = films.firstIndex(where: { $0.playItem.id == item.id }), i + 1 < films.count else { return nil }
        return films[(i + 1)...].first { !Self.isCopy($0.name, of: item.name) }?.playItem
    }

    private var autoNext: Bool { UserDefaults.standard.object(forKey: "player.autonext") as? Bool ?? true }

    /// Cùng mã phim là bản khác của phim đang xem, không phải tập sau. Phim cắt nhiều phần (cd1, cd2, -A, -B) thì phần sau vẫn là tập sau.
    static func isCopy(_ name: String, of current: String) -> Bool {
        guard let code = MovieCode.known(current), MovieCode.known(name) == code else { return false }
        func part(_ name: String) -> String? {
            let base = (name as NSString).deletingPathExtension
            // Phim bộ: số tập đứng trên hết, "BBC 100 S01E02" không phải bản khác của S01E01.
            if let m = base.firstMatch(of: #/(?:^|[^\p{L}\d])(?:s(\d{1,2})[\s._-]?)?(?:e|ep|tập)[\s._-]?(\d{1,4})(?!\d)/#.ignoresCase()) {
                return "tập \(m.1.flatMap { Int($0) } ?? 0)-\(Int(m.2) ?? 0)"
            }
            if let m = base.firstMatch(of: #/[\s._-](?:cd|disc|part|pt)[\s._-]?(\d{1,2})(?!\d)/#.ignoresCase()) { return String(Int(m.1) ?? 0) }
            return base.firstMatch(of: #/\d[\s._-]?([a-d])$/#.ignoresCase()).map { $0.1.lowercased() }
        }
        guard let mine = part(current), let other = part(name) else { return true }
        return mine == other
    }

    /// Hết phim: còn tập sau thì đếm ngược rồi tự sang, không thì đóng.
    private func finished() {
        guard autoNext, let next = nextItem else { return close() }
        dropPlayer()
        waiting = nil
        drag = nil
        isPlaying = false
        isLoading = false
        // Đang nghe lúc khoá màn hình: đứng lại, đừng mở hình khi app nằm nền.
        let isAway = UIApplication.shared.applicationState == .background
        upNext = (next, isAway ? nil : Self.countdown)
        counting?.cancel()
        guard !isAway else { return }
        counting = Task { [weak self] in
            for left in stride(from: Self.countdown - 1, through: 0, by: -1) {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self, self.upNext != nil else { return }
                self.upNext?.left = left
            }
            self?.playNext()
        }
    }

    /// Thôi đếm, đứng lại chờ anh chọn. Rời app giữa lúc đếm cũng vậy, khỏi tự phát lúc không ai xem.
    func cancelNext() {
        counting?.cancel()
        upNext?.left = nil
    }

    func playNext() {
        guard let next = nextItem else { return }
        save()
        open(next, at: history.entries[next.id]?.position ?? 0)
    }

    // MARK: - Tiếng và phụ đề có sẵn

    private func refreshTracks(_ p: VLCMediaPlayer) {
        let audio = Self.tracks(p.audioTrackNames, p.audioTrackIndexes)
        let inside = Self.tracks(p.videoSubTitlesNames, p.videoSubTitlesIndexes)
        if audio != audioTracks { audioTracks = audio }
        if inside != subtitleTracks { subtitleTracks = inside }
        if chapters.isEmpty && ticks < 400 { readChapters(p) }
        if audioTrack != p.currentAudioTrackIndex { audioTrack = p.currentAudioTrackIndex }
        // Đang dùng file rời thì tắt phụ đề VLC tự bật trong phim, khỏi chồng chữ.
        if (subtitles.selected != nil || subtitles.heard != nil) && p.currentVideoSubTitleIndex != -1 { p.currentVideoSubTitleIndex = -1 }
        if subtitleTrack != p.currentVideoSubTitleIndex { subtitleTrack = p.currentVideoSubTitleIndex }
        // VLC tính bằng micro giây.
        let late = showsInsideSubtitle ? Int(subtitles.offset) * 1000 : 0
        if p.currentVideoSubTitleDelay != late { p.currentVideoSubTitleDelay = late }
    }

    /// VLC đọc ra danh sách chương sau khi phim đã chạy một lúc.
    private func readChapters(_ p: VLCMediaPlayer) {
        let list = p.chapterDescriptions(ofTitle: max(0, p.currentTitleIndex)).enumerated().compactMap { i, one -> Chapter? in
            guard let info = one as? [String: Any], let at = (info[VLCChapterDescriptionTimeOffset] as? NSNumber)?.int64Value else { return nil }
            let name = (info[VLCChapterDescriptionName] as? String ?? "").trimmingCharacters(in: .whitespaces)
            return Chapter(id: i, name: name.isEmpty ? "Chương \(i + 1)" : name, start: at)
        }
        if list.count > 1 { chapters = list }
    }

    /// Chương đang xem.
    var chapter: Chapter? { chapters.last { $0.start <= position + 500 } }

    private static func tracks(_ names: [Any], _ ids: [Any]) -> [MediaTrack] {
        zip(names, ids).compactMap { name, id in
            guard let id = (id as? NSNumber)?.int32Value else { return nil }
            return MediaTrack(id: id, name: id == -1 ? "Tắt" : (name as? String ?? "Rãnh \(id)"))
        }
    }

    /// Đang xem phụ đề nằm trong phim, do VLC vẽ.
    var showsInsideSubtitle: Bool { subtitles.selected == nil && subtitles.heard == nil && subtitleTrack != -1 }

    /// Hình phim cao bao nhiêu điểm ảnh trên màn: VLC đo chỗ của chữ theo đó. Phim ngang mà màn đang dọc thì tính như đã xoay.
    private var shownHeight: Double {
        var box = surface.bounds.size
        if box.width <= 0 || box.height <= 0 { box = UIScreen.main.bounds.size }
        if filmSize.width > filmSize.height && box.width < box.height { box = CGSize(width: box.height, height: box.width) }
        return min(box.height, box.width * filmSize.height / filmSize.width) * UIScreen.main.scale
    }

    /// VLC chỉ nhận cỡ và chỗ của chữ lúc mở phim: mở lại đúng chỗ đang xem, giữ rãnh đang chọn.
    func restyleInside() {
        guard started, !isFloating, showsInsideSubtitle, SubtitleStyle.shared.options(picture: shownHeight) != styleInUse else { return }
        let wasPlaying = isPlaying
        keepTracks()
        isPlaying = true
        isLoading = true
        startPlayer()
        if !wasPlaying { pausesOnStart = true }
    }

    /// Nhớ rãnh đang chọn trước khi mở lại phim. Lần mở trước chưa kịp chọn lại thì giữ điều đã nhớ.
    private func keepTracks() { wanted = (wanted?.audio ?? pickedAudio, wanted?.subtitle ?? subtitleTrack) }

    /// Chọn lại rãnh sau khi mở lại phim; VLC cần một lúc mới đọc ra các rãnh.
    private func pickWanted(_ p: VLCMediaPlayer) {
        guard let want = wanted else { return }
        // Phim không có phụ đề bên trong thì vẫn phải chọn lại rãnh tiếng.
        if let audio = want.audio, Self.tracks(p.audioTrackNames, p.audioTrackIndexes).contains(where: { $0.id == audio }) {
            p.currentAudioTrackIndex = audio
            wanted?.audio = nil
        }
        if let subtitle = want.subtitle, Self.tracks(p.videoSubTitlesNames, p.videoSubTitlesIndexes).contains(where: { $0.id == subtitle }) {
            p.currentVideoSubTitleIndex = subtitle
            wanted?.subtitle = nil
        }
        if wanted?.audio == nil && wanted?.subtitle == nil { wanted = nil }
    }

    /// Đang có phụ đề, của app hay của phim.
    var showsSubtitle: Bool { subtitles.selected != nil || subtitles.heard != nil || subtitleTrack != -1 }

    func selectAudio(_ id: Int32) {
        wanted?.audio = nil
        player?.currentAudioTrackIndex = id
        audioTrack = id
        pickedAudio = id
        subtitles.use(track: id)
        checksReady = true
    }

    /// Phụ đề trong phim; -1 là tắt hết, kể cả file rời.
    func selectSubtitle(_ id: Int32) {
        wanted?.subtitle = nil
        subtitles.select(nil)
        player?.currentVideoSubTitleIndex = id
        subtitleTrack = id
        restyleInside()
    }

    // MARK: - Xoay màn hình (cùng luật với PlayerRotate của readerPM)

    /// Biết cỡ hình rồi thì phim cao đứng dọc, phim rộng nằm ngang; đã bấm nút xoay thì theo người xem.
    private func checkShape(_ p: VLCMediaPlayer) {
        guard !turnedByHand, !shapeDecided, let size = Self.pictureSize(p) else { return }
        shapeDecided = true
        ScreenOrientation.set(size.height > size.width ? .portrait : .landscape)
    }

    /// Từ khung thu nhỏ trở lại toàn màn hình: xoay theo phim như lúc mới mở.
    func turnToFilm() {
        turnedByHand = false
        shapeDecided = false
    }

    func rotate() {
        turnedByHand = true
        let toUpright = !ScreenOrientation.isUpright
        ScreenOrientation.set(toUpright ? .portrait : .landscape)
        flash(toUpright ? "Xem dọc" : "Xem ngang")
    }

    /// Cỡ hình sau khi tính góc xoay ghi trong file (clip quay bằng điện thoại).
    private static func pictureSize(_ p: VLCMediaPlayer) -> CGSize? {
        for case let track as [String: Any] in p.media?.tracksInformation ?? [] {
            guard track[VLCMediaTracksInformationType] as? String == VLCMediaTracksInformationTypeVideo,
                  let w = (track[VLCMediaTracksInformationVideoWidth] as? NSNumber)?.doubleValue,
                  let h = (track[VLCMediaTracksInformationVideoHeight] as? NSNumber)?.doubleValue,
                  w > 0, h > 0 else { continue }
            let turn = (track[VLCMediaTracksInformationVideoOrientation] as? NSNumber)?.uintValue ?? 0
            let sideways = turn >= VLCMediaOrientation.leftTop.rawValue
            return sideways ? CGSize(width: h, height: w) : CGSize(width: w, height: h)
        }
        let size = p.videoSize
        return size.width > 0 && size.height > 0 ? size : nil
    }

    // MARK: - Độ sáng, âm lượng, dòng nhắc

    func currentLevel(_ kind: Level) -> Float {
        kind == .brightness ? Float(UIScreen.main.brightness) : surface.volume
    }

    func setLevel(_ kind: Level, _ value: Float) {
        let v = min(1, max(0, value))
        switch kind {
        case .brightness:
            if firstBrightness == nil { firstBrightness = UIScreen.main.brightness }
            UIScreen.main.brightness = CGFloat(max(0.01, v))
        case .volume:
            surface.volume = v
        }
        level = (kind, v)
        levelTask?.cancel()
        levelTask = Task {
            try? await Task.sleep(for: .seconds(0.9))
            if !Task.isCancelled { level = nil }
        }
    }

    func flash(_ text: String, seconds: Double = 1.2) {
        hint = text
        hintTask?.cancel()
        hintTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { hint = nil }
        }
    }
}

extension PlayerModel: VLCMediaPlayerDelegate {
    nonisolated func mediaPlayerStateChanged(_ aNotification: Notification) {
        let sender = (aNotification.object as? VLCMediaPlayer).map { ObjectIdentifier($0) }
        Task { @MainActor in self.stateChanged(from: sender) }
    }
}

#if DEBUG
/// Cho bài tự thử nhìn vào VLC.
extension PlayerModel {
    var insideDelay: Int { player?.currentVideoSubTitleDelay ?? 0 }
    var insideTrack: Int32 { player?.currentVideoSubTitleIndex ?? -1 }
    /// Mở lại phim đúng như lúc phóng to từ cửa sổ nhỏ.
    func reopenAsIfFloated() {
        isFloating = true
        floatEnded(at: position, returns: true)
    }
    var isStarted: Bool { started }

    func snapshot(_ file: URL) { player?.saveVideoSnapshot(at: file.path, withWidth: 640, andHeight: 360) }
}
#endif
