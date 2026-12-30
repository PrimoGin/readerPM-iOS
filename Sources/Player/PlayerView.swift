import SwiftUI

/// Màn trình phát (minh hoạ số 5), thêm nút xoay như readerPM.
struct PlayerView: View {
    let model: PlayerModel

    fileprivate enum Panel { case speed, fit, audio, subtitle, sleep, chapter }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(Playback.self) private var playback
    @Environment(\.verticalSizeClass) private var height
    @State private var showsControls = true
    @State private var locked = false
    @State private var showsUnlock = false
    @State private var panel: Panel?
    @State private var scrub: Double?
    @State private var searchesSubtitles = false
    @State private var opensFolder = false
    @State private var editsNames = false
    @State private var resumesAfterSearch = false
    @State private var hideTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            PlayerCanvas(model: model, locked: locked, onTap: tapped)
                .ignoresSafeArea()

            if let error = model.error {
                failure(error)
            } else if model.isFloating {
                floatingNote
            } else if let next = model.upNext {
                nextCard(next.item, next.left)
            } else {
                SubtitleOverlay(subtitles: model.subtitles, lifted: showsControls && !locked, isInside: model.showsInsideSubtitle,
                                extra: model.loop == nil ? 0 : 46)
                if model.isLoading {
                    ProgressView().controlSize(.large).tint(.white).allowsHitTesting(false)
                }
                if showsControls && !locked { controls.transition(.opacity) }
                if let waiting = model.waiting { waitCard(waiting.ready, waiting.need) }
                hud.allowsHitTesting(false)
                if locked && showsUnlock { unlockButton.transition(.opacity) }
            }
        }
        .asksForAppleTranslate()
        .overlayPreferenceValue(PanelSpots.self) { spots in
            GeometryReader { room in
                if let panel, model.error == nil, !model.isFloating, model.upNext == nil {
                    card(panel, spots[panel].map { room[$0] }, room.size).transition(.asymmetric(insertion: .identity, removal: .opacity))
                }
            }
        }
        .foregroundStyle(.white)
        .background(Color.black.ignoresSafeArea())
        .animation(.easeOut(duration: 0.2), value: showsControls)
        .animation(.easeOut(duration: 0.2), value: showsUnlock)
        .animation(.easeOut(duration: 0.2), value: panel)
        .overlay { if Privacy.shared.isOn && scenePhase != .active { PrivacyCover() } }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .sheet(isPresented: $searchesSubtitles) {
            if resumesAfterSearch && !model.isPlaying { model.togglePlay() }
        } content: {
            SubtitleSearchSheet(model: model)
        }
        .sheet(isPresented: $opensFolder) {
            if resumesAfterSearch && !model.isPlaying { model.togglePlay() }
        } content: {
            SubtitleFolderSheet(model: model)
        }
        .sheet(isPresented: $editsNames) {
            if resumesAfterSearch && !model.isPlaying { model.togglePlay() }
        } content: {
            NameListSheet(subtitles: model.subtitles)
        }
        .onAppear(perform: hideLater)
        #if DEBUG
        .task {
            guard CommandLine.arguments.contains("--panel") || CommandLine.arguments.contains("--mo") else { return }
            try? await Task.sleep(for: .seconds(4))
            guard CommandLine.arguments.contains("--mo") else { return panel = .subtitle }
            switch CommandLine.arguments.last {
            case "tim": searchesSubtitles = true
            case "thu-muc": opensFolder = true
            case "ten": editsNames = true
            case "am-thanh": panel = .audio
            case "toc-do": panel = .speed
            case "lap":
                model.startLoop()
                try? await Task.sleep(for: .seconds(4))
                model.setLoopEnd()
            case "the-doc":
                model.rotate()
                model.pause()
                try? await Task.sleep(for: .seconds(2))
                panel = .subtitle
            case "doc":
                model.rotate()
                model.pause()
            default: panel = .subtitle
            }
        }
        #endif
        .onChange(of: model.isPlaying) { showControls() }
        .onChange(of: SubtitleStyle.shared.settled) { model.restyleInside() }
        .onChange(of: scenePhase) { _, phase in
            // Đang có cửa sổ nhỏ thì ra ngoài vẫn xem tiếp.
            if phase == .background && !model.isFloating { model.pause() }
            if phase == .background { model.cancelNext() }
        }
    }

    // MARK: - Ẩn hiện nút

    private func tapped() {
        if locked {
            showsUnlock.toggle()
            hideLater()
        } else if panel != nil {
            panel = nil
            hideLater()
        } else if showsControls {
            showsControls = false
        } else {
            showControls()
        }
    }

    private func showControls() {
        showsControls = true
        hideLater()
    }

    private func hideLater() {
        hideTask?.cancel()
        #if DEBUG
        // Bài bấm thử chạy chậm: giữ nút đứng yên để kịp bấm.
        if UserDefaults.standard.bool(forKey: "giu-nut") { return }
        #endif
        hideTask = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            showsUnlock = false
            if model.isPlaying && panel == nil && scrub == nil { showsControls = false }
        }
    }

    // MARK: - Nút

    private var controls: some View {
        GlassGroup { controlRows }
        .padding(.horizontal, height == .compact ? 8 : 12)
        .padding(.vertical, 8)
        .background {
            // Kính thật cần thấy hình phía sau, nên nền tối ở mép nhạt hơn kiểu kính mờ.
            let deep = Liquid.isReal ? 0.5 : 0.75, light = Liquid.isReal ? 0.05 : 0.15
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(deep), location: 0),
                    .init(color: .black.opacity(light), location: 0.35),
                    .init(color: .black.opacity(light), location: 0.6),
                    .init(color: .black.opacity(deep), location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }

    private var controlRows: some View {
        VStack(spacing: 0) {
            topBar
            // Cầm dọc thì thanh trên không đủ chỗ: nhãn xuống dòng riêng, tên phim hiện được dài hơn.
            if height != .compact { badgeButton.frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 8) }
            Spacer(minLength: 0)
            HStack(spacing: 40) {
                icon("gobackward.10", "Lùi 10 giây", size: 25, box: 58) { model.jump(-1); hideLater() }
                Button {
                    model.togglePlay()
                } label: {
                    PlayPauseIcon(isPlaying: model.isPlaying)
                        .frame(width: 78, height: 78)
                        .liquid(Circle(), touch: true)
                        .contentShape(Circle())
                }
                .buttonStyle(PressIn(scale: 0.9))
                .accessibilityLabel(model.isPlaying ? "Tạm dừng" : "Phát")
                icon("goforward.10", "Tới 10 giây", size: 25, box: 58) { model.jump(1); hideLater() }
            }
            Spacer(minLength: 0)
            bottomBar
        }
    }

    @ViewBuilder private var badgeButton: some View {
        if let badge {
            Button { panel = .subtitle } label: {
                Text(badge)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 14)
                    .frame(minHeight: 34)
                    .accentPlate(in: Capsule())
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
        }
    }

    private var topBar: some View {
        HStack(spacing: 6) {
            icon("chevron.left", "Đóng", size: 18) { model.close() }
            Text(Privacy.shared.isOn ? "" : model.item.name)
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            if height == .compact { badgeButton }
            icon("rotate.right", "Xoay màn hình", size: 17) { model.rotate(); hideLater() }
            icon("captions.bubble", "Phụ đề", size: 17) { panel = .subtitle }.spot(.subtitle)
            icon("speaker.wave.2", "Âm thanh", size: 17) { panel = .audio }.spot(.audio)
            Menu {
                Button("Thu nhỏ trong app", systemImage: "arrow.down.right.and.arrow.up.left") { playback.shrink() }
                Button("Cửa sổ nhỏ, ra ngoài app vẫn xem", systemImage: "pip.enter") { model.float() }
                    .disabled(!FloatingWindow.isSupported)
                if model.loop == nil {
                    Button("Lặp một đoạn", systemImage: "repeat") { model.startLoop(); showControls() }
                } else {
                    Button("Thôi lặp đoạn", systemImage: "repeat") { model.stopLoop() }
                }
                Button(model.sleepAt == nil ? "Hẹn giờ tắt" : "Hẹn giờ tắt (đang hẹn)", systemImage: "moon.zzz") { panel = .sleep }
            } label: {
                Image(systemName: model.sleepAt == nil ? "ellipsis" : "moon.zzz.fill")
                    .font(.system(size: 17, weight: .medium))
                    .frame(width: 44, height: 44)
                    .liquid(Circle(), touch: true)
                    .contentShape(Circle())
            }
            .accessibilityLabel("Thêm")
            .spot(.sleep)
        }
    }

    /// "AI · Groq" (minh hoạ số 5), hoặc "Dịch · Groq" với file phụ đề rời.
    private var badge: String? {
        #if DEBUG
        if let sample = UserDefaults.standard.string(forKey: "nhan") { return sample }
        #endif
        let subtitles = model.subtitles
        let engine = subtitles.translates ? subtitles.engine?.rawValue : nil
        if subtitles.isTranslatedByPikPak { return "AI · PikPak" }
        if subtitles.heard != nil { return engine.map { "AI · " + $0 } ?? "Phụ đề AI" }
        return engine.map { "Dịch · " + $0 }
    }

    /// Đứng giữa màn hình trong lúc chờ phụ đề AI.
    private func waitCard(_ ready: Int64, _ need: Int64) -> some View {
        VStack(spacing: 12) {
            Text("Đang chuẩn bị phụ đề").font(.headline)
            ProgressView(value: Double(max(0, ready)), total: Double(max(1, need))).tint(Palette.accent)
            Text("Có sẵn \(ready / 1000) trên \(need / 1000) giây").font(.footnote.monospacedDigit()).foregroundStyle(Palette.textMuted)
            Button("Xem luôn") { model.skipWaiting() }
                .font(.body.weight(.semibold))
                .padding(.horizontal, 26)
                .frame(minHeight: 44)
                .accentPlate(in: Capsule())
                .buttonStyle(.plain)
        }
        .padding(20)
        .frame(width: 270)
        .liquid(RoundedRectangle(cornerRadius: 24, style: .continuous), tint: Palette.surface.opacity(0.5))
    }

    private var bottomBar: some View {
        VStack(spacing: 2) {
            if let loop = model.loop { loopBar(loop.from, loop.to) }
            HStack(spacing: 16) {
                Text(clock(shownPosition))
                SeekBar(value: progress, marks: marks, loop: loopShare, label: { clock(Int64($0 * Double(model.duration))) }) { scrub = $0 } end: { to in
                    model.seek(to: Int64(to * Double(model.duration)))
                    scrub = nil
                    hideLater()
                } nudge: { model.jump($0) }
                .disabled(model.duration <= 0)
                Text(clock(model.duration))
            }
            .font(.footnote.monospacedDigit())
            .padding(.horizontal, 8)

            HStack(spacing: height == .compact ? 10 : 6) {
                word("Tốc độ " + speedText(model.speed)) { panel = .speed }.spot(.speed)
                word(height != .compact && !model.chapters.isEmpty ? "Khung" : "Khung hình") { panel = .fit }.spot(.fit)
                if !model.chapters.isEmpty { word("Chương") { panel = .chapter }.spot(.chapter) }
                word(height != .compact && !model.chapters.isEmpty ? "Khoá" : "Khoá màn hình") {
                    locked = true
                    showsControls = false
                    showsUnlock = true
                    hideLater()
                }
                word("Tập kế") { model.playNext(); showControls() }
                    .disabled(model.nextItem == nil)
                    .opacity(model.nextItem == nil ? 0.4 : 1)
            }
        }
    }

    /// Đánh dấu đoạn cần lặp: bấm Đầu hoặc Cuối để dời tới chỗ đang xem.
    private func loopBar(_ from: Int64, _ to: Int64?) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "repeat").font(.footnote.weight(.bold)).foregroundStyle(Palette.accent2).accessibilityHidden(true)
            edge("Đầu " + clock(from), "Dời đầu đoạn tới chỗ đang xem") { model.setLoopStart() }
            edge(to.map { "Cuối " + clock($0) } ?? "Đặt cuối", "Đặt cuối đoạn ở chỗ đang xem", isNext: to == nil) { model.setLoopEnd() }
            Button { model.stopLoop() } label: {
                Image(systemName: "xmark").font(.footnote.weight(.bold)).frame(width: 40, height: 40).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .liquid(Circle(), touch: true)
            .accessibilityLabel("Thôi lặp đoạn")
        }
        .padding(.bottom, 4)
    }

    @ViewBuilder private func edge(_ text: String, _ hint: String, isNext: Bool = false, _ action: @escaping () -> Void) -> some View {
        let label = Text(text).font(.subheadline.weight(.semibold).monospacedDigit()).padding(.horizontal, 16).frame(minHeight: 40).contentShape(Capsule())
        Button { action(); hideLater() } label: {
            if isNext { label.accentPlate(in: Capsule()) } else { label.liquid(Capsule(), touch: true) }
        }
        .buttonStyle(.plain)
        .accessibilityHint(hint)
    }

    private var loopShare: ClosedRange<Double>? {
        guard let loop = model.loop, model.duration > 0 else { return nil }
        let from = Double(loop.from) / Double(model.duration)
        return from...max(from, Double(loop.to ?? model.position) / Double(model.duration))
    }

    /// Đầu mỗi chương trên thanh tua, 0 tới 1.
    private var marks: [Double] {
        model.duration > 0 ? model.chapters.dropFirst().map { Double($0.start) / Double(model.duration) } : []
    }

    private var progress: Double {
        model.duration > 0 ? min(1, max(0, Double(model.drag?.to ?? model.position) / Double(model.duration))) : 0
    }

    private var shownPosition: Int64 {
        scrub.map { Int64($0 * Double(model.duration)) } ?? model.drag?.to ?? model.position
    }

    private func icon(_ name: String, _ label: String, size: CGFloat, box: CGFloat = 44,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: size, weight: .medium))
                .frame(width: box, height: box)
                .liquid(Circle(), touch: true)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func word(_ text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .padding(.horizontal, 5)
                .frame(maxWidth: .infinity, minHeight: 40)
                .liquid(Capsule(), touch: true)
                .contentShape(Capsule())
        }
        .buttonStyle(PressIn())
    }

    private var unlockButton: some View {
        VStack {
            Spacer()
            Button {
                locked = false
                showsUnlock = false
                showControls()
            } label: {
                Label("Mở khoá", systemImage: "lock.open")
                    .font(.body.weight(.semibold))
                    .padding(.horizontal, 22)
                    .frame(minHeight: 48)
                    .liquid(Capsule(), touch: true)
            }
            .buttonStyle(.plain)
            .padding(.bottom, 24)
        }
    }

    // MARK: - Dòng nhắc giữa màn hình

    private var hud: some View {
        VStack {
            if model.isHoldingFast {
                pill(Text("Đang phát 2x"))
            } else if let drag = model.drag {
                pill(HStack(spacing: 10) {
                    Text(clock(drag.to) + " / " + clock(model.duration))
                    Text((drag.to < drag.from ? "−" : "+") + clock(abs(drag.to - drag.from))).foregroundStyle(Palette.tabActive)
                }.monospacedDigit())
            } else if let level = model.level {
                LevelPill(icon: level.kind == .brightness ? "sun.max.fill" : level.value > 0 ? "speaker.wave.2.fill" : "speaker.slash.fill", share: Double(level.value))
            } else if let hint = model.hint {
                pill(Text(hint).monospacedDigit())
            }
            Spacer()
        }
        .animation(Motion.spring(0.4), value: model.level == nil)
        .padding(.top, 60)
    }

    private func pill(_ content: some View) -> some View {
        content
            .font(.callout.weight(.semibold))
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
            .background(.black.opacity(0.65), in: Capsule())
    }

    private var floatingNote: some View {
        VStack(spacing: 16) {
            Image(systemName: "pip").font(.system(size: 44)).foregroundStyle(Palette.textMuted)
            Text("Phim đang chạy trong cửa sổ nhỏ. Anh về màn hình chính được, phim vẫn chạy. Cửa sổ nhỏ không hiện phụ đề rời.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
            HStack(spacing: 12) {
                Button("Đóng phim") { model.close() }
                    .padding(.horizontal, 22)
                    .frame(minHeight: 48)
                    .background(Palette.surfaceRaised, in: Capsule())
                Button("Xem lại ở đây") { model.leaveFloat() }
                    .padding(.horizontal, 22)
                    .frame(minHeight: 48)
                    .accentPlate(in: Capsule())
            }
            .font(.body.weight(.semibold))
            .buttonStyle(.plain)
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }

    /// Hết phim, sắp sang tập kế.
    private func nextCard(_ next: PlayItem, _ left: Int?) -> some View {
        VStack(spacing: 14) {
            Text(left.map { "Tập kế sau \($0) giây" } ?? "Đã dừng, chưa sang tập kế").font(.headline).monospacedDigit()
            if !Privacy.shared.isOn {
                Text(next.name).font(.subheadline).foregroundStyle(Palette.textMuted).multilineTextAlignment(.center).lineLimit(3)
            }
            if let left {
                ProgressView(value: Double(PlayerModel.countdown - left), total: Double(PlayerModel.countdown))
                    .tint(Palette.accent)
                    .animation(.linear(duration: 1), value: left)
            }
            HStack(spacing: 12) {
                Button(left == nil ? "Đóng phim" : "Huỷ") { if left == nil { model.close() } else { model.cancelNext() } }
                    .padding(.horizontal, 22)
                    .frame(minHeight: 48)
                    .background(Palette.surfaceRaised, in: Capsule())
                Button("Xem luôn") { model.playNext(); showControls() }
                    .padding(.horizontal, 22)
                    .frame(minHeight: 48)
                    .accentPlate(in: Capsule())
            }
            .font(.body.weight(.semibold))
            .buttonStyle(.plain)
        }
        .padding(24)
        .frame(width: 320)
        .background(Palette.surface.opacity(0.95), in: RoundedRectangle(cornerRadius: 20))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }

    private func failure(_ text: String) -> some View {
        VStack(spacing: 16) {
            Text(text).multilineTextAlignment(.center)
            HStack(spacing: 12) {
                Button("Đóng") { model.close() }
                    .padding(.horizontal, 22)
                    .frame(minHeight: 48)
                    .background(Palette.surfaceRaised, in: Capsule())
                Button("Thử lại") { model.retry() }
                    .padding(.horizontal, 22)
                    .frame(minHeight: 48)
                    .accentPlate(in: Capsule())
            }
            .font(.body.weight(.semibold))
            .buttonStyle(.plain)
        }
        .padding(24)
    }

    // MARK: - Thẻ bung từ nút

    private struct Choice: Identifiable {
        let id: String
        let title: String
        let selected: Bool
        let pick: () -> Void
    }

    /// Thẻ bung ra từ nút `panel`; chạm ra ngoài là đóng.
    private func card(_ panel: Panel, _ button: CGRect?, _ room: CGSize) -> some View {
        // Nút vừa ẩn mất (thanh nút tự ẩn): coi như bấm ở góc phải trên.
        let spot = button ?? CGRect(x: room.width - 60, y: 8, width: 44, height: 44)
        return ZStack {
            Color.black.opacity(0.001)
                .ignoresSafeArea()
                .onTapGesture { shut() }
                .accessibilityLabel("Đóng bảng")
                .accessibilityAddTraits(.isButton)
            PopCard(button: spot, room: room, width: panel == .subtitle ? 292 : panel == .speed || panel == .sleep || panel == .fit ? 216 : 270) {
                if panel == .subtitle {
                    SubtitlePanel(model: model, search: { leave { searchesSubtitles = true } }, folder: { leave { opensFolder = true } },
                                  names: { leave { editsNames = true } }, done: shut)
                } else { list(panel) }
            }
            .id(panel)
        }
    }

    private func shut() {
        panel = nil
        hideLater()
    }

    /// Mở màn khác từ trong thẻ: dừng phim, đóng màn đó thì phát tiếp.
    private func leave(_ open: () -> Void) {
        panel = nil
        resumesAfterSearch = model.isPlaying
        model.pause()
        open()
    }

    private func list(_ panel: Panel) -> some View {
        let choices = self.choices(panel)
        return VStack(alignment: .leading, spacing: 0) {
            Text(title(panel)).font(.footnote.weight(.semibold)).foregroundStyle(Palette.textMuted)
                .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
            if choices.isEmpty { Text("Chưa đọc được rãnh tiếng.").font(.subheadline).foregroundStyle(Palette.textMuted).padding(12) }
            ForEach(choices) { choice in
                Button {
                    Motion.tick()
                    choice.pick()
                    Task {
                        // Để thấy dấu tích vẽ xong rồi thẻ mới đóng.
                        try? await Task.sleep(for: .milliseconds(Motion.isReduced ? 0 : 320))
                        if self.panel == panel { shut() }
                    }
                } label: {
                    HStack {
                        Text(choice.title).multilineTextAlignment(.leading)
                        Spacer()
                        CheckDot(isOn: choice.selected, size: 22)
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressIn(scale: 0.98))
                .accessibilityAddTraits(choice.selected ? .isSelected : [])
            }
        }
        .foregroundStyle(Palette.text)
        .padding(6)
    }

    private func title(_ panel: Panel) -> String {
        switch panel {
        case .speed: return "Tốc độ"
        case .fit: return "Khung hình"
        case .audio: return "Âm thanh"
        case .subtitle: return "Phụ đề"
        case .sleep: return "Hẹn giờ tắt"
        case .chapter: return "Chương"
        }
    }

    private func choices(_ panel: Panel) -> [Choice] {
        switch panel {
        case .speed:
            return PlayerModel.speeds.map { value in
                Choice(id: "\(value)", title: speedText(value), selected: value == model.speed) { model.setSpeed(value) }
            }
        case .fit:
            return PictureFit.allCases.map { value in
                Choice(id: value.id, title: value.rawValue, selected: value == model.fit) { model.setFit(value) }
            }
        case .audio:
            return model.audioTracks.map { track in
                Choice(id: "\(track.id)", title: track.name, selected: track.id == model.audioTrack) {
                    model.selectAudio(track.id)
                }
            }
        case .subtitle:
            return [] // SubtitlePanel lo riêng
        case .chapter:
            let now = model.chapter?.id
            return model.chapters.map { one in
                Choice(id: "\(one.id)", title: clock(one.start) + "  " + one.name, selected: one.id == now) { model.seek(to: one.start) }
            }
        case .sleep:
            var list = [15, 30, 45, 60, 90].map { minutes in
                Choice(id: "\(minutes)", title: "Sau \(minutes) phút", selected: false) { model.sleep(after: minutes) }
            }
            if let at = model.sleepAt {
                let left = max(1, Int((at.timeIntervalSinceNow / 60).rounded(.up)))
                list.insert(Choice(id: "off", title: "Bỏ hẹn (còn \(left) phút)", selected: true) { model.sleep(after: nil) }, at: 0)
            }
            return list
        }
    }

    private func speedText(_ value: Float) -> String {
        String(format: "%g", Double(value)).replacingOccurrences(of: ".", with: ",") + "x"
    }
}

/// Chỗ đứng của từng nút mở thẻ, để thẻ bung ra đúng nút đó.
private struct PanelSpots: PreferenceKey {
    static var defaultValue: [PlayerView.Panel: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [PlayerView.Panel: Anchor<CGRect>], nextValue: () -> [PlayerView.Panel: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

private extension View {
    func spot(_ panel: PlayerView.Panel) -> some View { anchorPreference(key: PanelSpots.self, value: .bounds) { [panel: $0] } }
}
