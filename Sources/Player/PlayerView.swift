import SwiftUI

/// Màn trình phát (minh hoạ số 5), thêm nút xoay như readerPM.
struct PlayerView: View {
    let model: PlayerModel

    private enum Panel { case speed, fit, audio, subtitle, sleep, chapter }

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
                SubtitleOverlay(subtitles: model.subtitles, lifted: showsControls && !locked, isInside: model.showsInsideSubtitle)
                if model.isLoading {
                    ProgressView().controlSize(.large).tint(.white).allowsHitTesting(false)
                }
                if showsControls && !locked { controls.transition(.opacity) }
                if let waiting = model.waiting { waitCard(waiting.ready, waiting.need) }
                hud.allowsHitTesting(false)
                if locked && showsUnlock { unlockButton.transition(.opacity) }
                if let panel { panelView(panel).transition(.move(edge: .trailing).combined(with: .opacity)) }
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
        hideTask = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            showsUnlock = false
            if model.isPlaying && panel == nil && scrub == nil { showsControls = false }
        }
    }

    // MARK: - Nút

    private var controls: some View {
        VStack(spacing: 0) {
            topBar
            // Cầm dọc thì thanh trên không đủ chỗ: nhãn xuống dòng riêng, tên phim hiện được dài hơn.
            if height != .compact { badgeButton.frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 8) }
            Spacer(minLength: 0)
            HStack(spacing: 48) {
                icon("gobackward.10", "Lùi 10 giây", size: 28, box: 56) { model.jump(-1); hideLater() }
                Button {
                    model.togglePlay()
                } label: {
                    Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 32))
                        .frame(width: 76, height: 76)
                        .background(Palette.surfaceRaised.opacity(0.9), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(model.isPlaying ? "Tạm dừng" : "Phát")
                icon("goforward.10", "Tới 10 giây", size: 28, box: 56) { model.jump(1); hideLater() }
            }
            Spacer(minLength: 0)
            bottomBar
        }
        .padding(.horizontal, height == .compact ? 8 : 12)
        .padding(.vertical, 8)
        .background {
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.7), location: 0),
                    .init(color: .black.opacity(0.15), location: 0.35),
                    .init(color: .black.opacity(0.15), location: 0.6),
                    .init(color: .black.opacity(0.8), location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)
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
                    .background(Palette.accentButton, in: Capsule())
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
        }
    }

    private var topBar: some View {
        HStack(spacing: 2) {
            icon("chevron.left", "Đóng", size: 20) { model.close() }
            Text(Privacy.shared.isOn ? "" : model.item.name)
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            if height == .compact { badgeButton }
            icon("rotate.right", "Xoay màn hình", size: 19) { model.rotate(); hideLater() }
            icon("captions.bubble", "Phụ đề", size: 19) { panel = .subtitle }
            icon("speaker.wave.2", "Âm thanh", size: 19) { panel = .audio }
            Menu {
                Button("Thu nhỏ trong app", systemImage: "arrow.down.right.and.arrow.up.left") { playback.shrink() }
                Button("Cửa sổ nhỏ, ra ngoài app vẫn xem", systemImage: "pip.enter") { model.float() }
                    .disabled(!FloatingWindow.isSupported)
                Button(model.sleepAt == nil ? "Hẹn giờ tắt" : "Hẹn giờ tắt (đang hẹn)", systemImage: "moon.zzz") { panel = .sleep }
            } label: {
                Image(systemName: model.sleepAt == nil ? "ellipsis" : "moon.zzz.fill")
                    .font(.system(size: 19, weight: .medium))
                    .frame(width: 40, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Thêm")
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
                .background(Palette.accentButton, in: Capsule())
                .buttonStyle(.plain)
        }
        .padding(20)
        .frame(width: 270)
        .background(Palette.surface.opacity(0.95), in: RoundedRectangle(cornerRadius: 20))
    }

    private var bottomBar: some View {
        VStack(spacing: 2) {
            HStack(spacing: 12) {
                Text(clock(shownPosition))
                Slider(value: scrubBinding, in: 0...1) { editing in
                    if editing {
                        scrub = progress
                    } else {
                        if let scrub { model.seek(to: Int64(scrub * Double(model.duration))) }
                        scrub = nil
                        hideLater()
                    }
                }
                .tint(Palette.accent)
                .background { chapterMarks }
                .disabled(model.duration <= 0)
                .accessibilityLabel("Vị trí phim")
                Text(clock(model.duration))
            }
            .font(.footnote.monospacedDigit())
            .padding(.horizontal, 8)

            HStack(spacing: 0) {
                word("Tốc độ " + speedText(model.speed)) { panel = .speed }
                Spacer(minLength: 0)
                word("Khung hình") { panel = .fit }
                Spacer(minLength: 0)
                if !model.chapters.isEmpty {
                    word("Chương") { panel = .chapter }
                    Spacer(minLength: 0)
                }
                word(height != .compact && !model.chapters.isEmpty ? "Khoá" : "Khoá màn hình") {
                    locked = true
                    showsControls = false
                    showsUnlock = true
                    hideLater()
                }
                Spacer(minLength: 0)
                word("Tập kế") { model.playNext(); showControls() }
                    .disabled(model.nextItem == nil)
                    .opacity(model.nextItem == nil ? 0.4 : 1)
            }
        }
    }

    /// Vạch nhỏ ở đầu mỗi chương, nằm sau thanh tua.
    private var chapterMarks: some View {
        GeometryReader { space in
            // Nút tua của hệ thống rộng khoảng 28 điểm nên thanh thật ngắn hơn khung một chút.
            let room = space.size.width - 28
            ForEach(model.chapters.dropFirst()) { one in
                if model.duration > 0 {
                    Capsule().fill(.white.opacity(0.8)).frame(width: 2, height: 12)
                        .position(x: 14 + room * CGFloat(min(1, Double(one.start) / Double(model.duration))), y: space.size.height / 2)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private var progress: Double {
        model.duration > 0 ? min(1, max(0, Double(model.drag?.to ?? model.position) / Double(model.duration))) : 0
    }

    private var shownPosition: Int64 {
        scrub.map { Int64($0 * Double(model.duration)) } ?? model.drag?.to ?? model.position
    }

    private var scrubBinding: Binding<Double> {
        Binding(get: { scrub ?? progress }, set: { if scrub != nil { scrub = $0 } })
    }

    private func icon(_ name: String, _ label: String, size: CGFloat, box: CGFloat = 44,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: size, weight: .medium))
                .frame(width: box, height: box)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func word(_ text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.subheadline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 8)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
                    .background(Palette.surfaceRaised.opacity(0.92), in: Capsule())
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
                pill(HStack(spacing: 12) {
                    Image(systemName: level.kind == .brightness ? "sun.max.fill" : "speaker.wave.2.fill")
                    ProgressView(value: Double(level.value)).tint(.white).frame(width: 130)
                    Text("\(Int((level.value * 100).rounded()))%").monospacedDigit()
                })
            } else if let hint = model.hint {
                pill(Text(hint).monospacedDigit())
            }
            Spacer()
        }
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
                    .background(Palette.accentButton, in: Capsule())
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
                    .background(Palette.accentButton, in: Capsule())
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
                    .background(Palette.accentButton, in: Capsule())
            }
            .font(.body.weight(.semibold))
            .buttonStyle(.plain)
        }
        .padding(24)
    }

    // MARK: - Bảng chọn bên phải

    private struct Choice: Identifiable {
        let id: String
        let title: String
        let selected: Bool
        let pick: () -> Void
    }

    private func panelView(_ panel: Panel) -> some View {
        let choices = self.choices(panel)
        return HStack(spacing: 0) {
            Color.black.opacity(0.001)
                .ignoresSafeArea()
                .onTapGesture { self.panel = nil; hideLater() }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title(panel)).font(.headline)
                    Spacer()
                    icon("xmark", "Đóng bảng", size: 16) { self.panel = nil; hideLater() }
                }
                if panel == .subtitle {
                    SubtitlePanel(model: model, search: {
                        self.panel = nil
                        resumesAfterSearch = model.isPlaying
                        model.pause()
                        searchesSubtitles = true
                    }, folder: {
                        self.panel = nil
                        resumesAfterSearch = model.isPlaying
                        model.pause()
                        opensFolder = true
                    }, names: {
                        self.panel = nil
                        resumesAfterSearch = model.isPlaying
                        model.pause()
                        editsNames = true
                    }, done: { self.panel = nil; hideLater() })
                } else if choices.isEmpty {
                    Text("Chưa đọc được rãnh tiếng.")
                        .font(.subheadline)
                        .foregroundStyle(Palette.textMuted)
                }
                if !choices.isEmpty { ScrollView {
                    VStack(spacing: 0) {
                        ForEach(choices) { choice in
                            Button {
                                choice.pick()
                                self.panel = nil
                                hideLater()
                            } label: {
                                HStack {
                                    Text(choice.title).multilineTextAlignment(.leading)
                                    Spacer()
                                    if choice.selected {
                                        Image(systemName: "checkmark").foregroundStyle(Palette.tabActive)
                                    }
                                }
                                .frame(minHeight: 48)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(choice.selected ? .isSelected : [])
                        }
                    }
                } }
                Spacer(minLength: 0)
            }
            .padding(.leading, 20)
            .padding(.trailing, 12)
            .padding(.top, 8)
            .frame(width: 290)
            .background(Palette.surface.ignoresSafeArea())
        }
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
