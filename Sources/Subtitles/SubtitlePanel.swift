import SwiftUI

/// Thẻ "Phụ đề" trong trình phát. Trang đầu chỉ có việc hay dùng, phần còn lại nằm trong các trang bấm vào mới mở (Sơn duyệt 29/12).
struct SubtitlePanel: View {
    enum Page: String { case main, file, look, colors, more, ear }

    let model: PlayerModel
    let search: () -> Void
    let folder: () -> Void
    let names: () -> Void
    let done: () -> Void

    @State private var page = Page.main
    @State private var copied = false
    @State private var saved = ""
    @AppStorage("ai.ja") private var picked = HeardFilm.Kind.foreign.rawValue
    @AppStorage(Options.pikPakOriginal) private var sendsOriginal = true

    private var subtitles: SubtitleModel { model.subtitles }
    private var inside: [MediaTrack] { model.subtitleTracks.filter { $0.id != -1 } }

    private var isPikPak: Bool {
        #if DEBUG
        if CommandLine.arguments.contains("--so-sanh") { return true }
        #endif
        return model.item.source == .pikPak && model.item.server == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch page {
            case .main: main
            case .file: back("File phụ đề", to: .main); files
            case .look: back("Chỉnh chữ", to: .main); look
            case .colors: back("Màu, viền, bóng, nền", to: .look); SubtitleLookRows(isInside: model.showsInsideSubtitle).padding(.horizontal, 12)
            case .more: back("Thêm", to: .main); more
            case .ear: back("Máy nghe bằng", to: .more); ears
            }
        }
        .padding(6)
        .tint(Palette.tabActive)
        .foregroundStyle(Palette.text)
        #if DEBUG
        .task {
            // Bài thử mở thẳng một trang: `--mo phu-de-more`.
            if let last = CommandLine.arguments.last, last.hasPrefix("phu-de-"), let one = Page(rawValue: String(last.dropFirst(7))) { page = one }
        }
        #endif
    }

    // MARK: - Trang đầu

    @ViewBuilder private var main: some View {
        PopRow(icon: "nosign", title: "Tắt phụ đề", isOn: !model.showsSubtitle) {
            model.selectSubtitle(-1)
            done()
        }
        if isPikPak { cloud(.pikpakVi, "PikPak dịch sang tiếng Việt") }
        if AppleSpeech.isOn {
            let isOn = subtitles.heard?.kind == .appleVi
            PopRow(icon: "apple.logo", title: "iPhone dịch sang tiếng Việt", note: "Phim " + HeardFilm.name(of: isOn ? subtitles.heard?.language ?? "" : AppleSpeech.last) + (isOn ? ". Đổi tiếng trong Thêm" : ""), isOn: isOn) {
                if !isOn { model.hearFilm(.appleVi) }
                done()
            }
        }
        if AppleSpeech.isOn {
            let isOn = subtitles.heard?.kind == .apple
            PopRow(icon: "apple.logo", title: "iPhone nghe, \(engineName) dịch", note: "Phim " + HeardFilm.name(of: isOn ? subtitles.heard?.language ?? "" : AppleSpeech.last) + (isOn ? ". Đổi tiếng trong Thêm" : ""), isOn: isOn) {
                if !isOn { model.hearFilm(.apple) }
                done()
            }
        }
        hear(PickedEar.first, "Máy dịch sang tiếng Việt")
        PopLine()
        PopRow(icon: "doc.text", title: "File phụ đề", value: fileValue, opens: true) { go(.file) }
        PopRow(icon: "textformat.size", title: "Chỉnh chữ", opens: true) { go(.look) }
        PopRow(icon: "ellipsis", title: "Thêm", opens: true) { go(.more) }
        state
    }

    /// Bộ đang dịch thật; chưa dịch câu nào thì bộ đứng trước mà có khoá.
    private var engineName: String {
        let all = subtitles.translators
        if subtitles.heard?.kind == .apple, let now = subtitles.engine, now != .apple { return now.rawValue }
        let other: Translators.Engine = all.preferred == .gemini ? .groq : .gemini
        return (all.hints[all.preferred] == nil && all.hints[other] != nil ? other : all.preferred).rawValue
    }

    private var fileValue: String {
        if let now = subtitles.choices.first(where: { $0.id == subtitles.selected }) { return now.name }
        if model.showsInsideSubtitle, let now = inside.first(where: { $0.id == model.subtitleTrack }) { return now.name }
        let count = subtitles.choices.count + inside.count
        return count == 0 ? "chưa có" : "\(count)"
    }

    /// Máy đang nghe tới đâu, hạn mức PikPak, lỗi của bộ dịch.
    @ViewBuilder private var state: some View {
        if let heard = subtitles.heard { small(heard.status, isBad: heard.problem != nil) }
        if subtitles.heard?.problem != nil { PopRow(icon: "arrow.clockwise", title: "Thử nghe lại") { subtitles.heard?.retry() } }
        if let note = subtitles.note { small(note, isBad: true) }
    }

    // MARK: - File phụ đề

    @ViewBuilder private var files: some View {
        if subtitles.canCompare {
            PopRow(icon: "rectangle.split.1x2", title: subtitles.isComparing ? "Thôi so sánh, giữ bản A" : "So sánh hai bản") { subtitles.toggleCompare() }
        }
        if subtitles.isComparing {
            if subtitles.selected != nil { PopRow(icon: "arrow.up.arrow.down", title: "Đổi chỗ A và B") { subtitles.swap() } }
            small("Hiện hai bản cùng lúc: A chữ thường, B chữ \(SubtitleStyle.shared.look.color == 0xFFE45C ? "trắng" : "vàng"). Bấm một file để đổi bản B.")
        }
        ForEach(subtitles.choices) { choice in
            let mark = !subtitles.isComparing ? nil : subtitles.selected == choice.id ? "A" : subtitles.second == choice.id ? "B" : nil
            PopRow(icon: mark.map { $0.lowercased() + ".circle.fill" } ?? "captions.bubble", title: choice.name, note: choice.detail, isOn: subtitles.selected == choice.id && mark == nil) {
                let stays = subtitles.isComparing
                subtitles.choose(choice.id)
                if !stays { done() }
            }
            .accessibilityValue(mark.map { "Bản " + $0 } ?? "")
            .contextMenu {
                if choice.savedFile != nil { Button("Xoá phụ đề này", systemImage: "trash", role: .destructive) { subtitles.removeSaved(choice) } }
            }
        }
        if !inside.isEmpty {
            small("Có sẵn trong phim")
            ForEach(inside) { track in
                PopRow(icon: "film", title: track.name, isOn: model.showsInsideSubtitle && track.id == model.subtitleTrack) {
                    model.selectSubtitle(track.id)
                    done()
                }
            }
        }
        if subtitles.isLoading { small("Đang tải phụ đề…") } else if subtitles.choices.isEmpty && inside.isEmpty { small("Phim này chưa có file phụ đề nào.") }
        PopLine()
        PopRow(icon: "magnifyingglass", title: "Tìm trên SubtitleCat", action: search)
        PopRow(icon: "folder", title: "Mở thư mục phụ đề", action: folder)
    }

    // MARK: - Chỉnh chữ

    @ViewBuilder private var look: some View {
        VStack(alignment: .leading, spacing: 0) {
            SubtitleStyleRows(isInside: model.showsInsideSubtitle)
            if model.showsSubtitle {
                Text("Chữ sớm hay muộn").font(.footnote).foregroundStyle(Palette.textMuted).padding(.top, 8)
                SubtitleOffsetRow(subtitles: subtitles)
            }
        }
        .padding(.horizontal, 12)
        PopLine()
        PopRow(icon: "paintpalette", title: "Màu, viền, bóng, nền", opens: true) { go(.colors) }
    }

    // MARK: - Thêm

    @ViewBuilder private var more: some View {
        @Bindable var words = model.subtitles
        if subtitles.canTranslate {
            if !subtitles.isTranslatedByPikPak { toggle("character.bubble", "Dịch sang tiếng Việt", $words.translates) }
            if subtitles.isTranslatedByPikPak || subtitles.translates { toggle("text.below.photo", "Hiện cả tiếng gốc", $words.showsOriginal) }
            if subtitles.translates && !subtitles.isTranslatedByPikPak && subtitles.heard?.kind != .appleVi {
                PopRow(icon: "character.book.closed", title: "Bảng tên riêng", value: subtitles.names.isEmpty ? "" : "\(subtitles.names.count)", action: names)
            }
        } else { small(explanation) }
        PopLine()
        if let heard = subtitles.heard, !heard.isVietnamese || heard.kind == .tiny || heard.kind.isApple, !heard.kind.isPikPak { spoken(heard) }
        PopRow(icon: "ear", title: "Máy nghe bằng", note: PickedEar.kind.ear, opens: true) { go(.ear) }
        hear(PickedEar.vietnamese, "Phim nói tiếng Việt", "Hiện lời nói thành chữ", language: "vi")
        if subtitles.canSave {
            PopRow(icon: saved.isEmpty ? "square.and.arrow.down" : "checkmark", title: "Lưu phụ đề hiện có", note: saved.isEmpty ? "Ghi ra file .srt, đang nghe dở cũng lưu được" : saved) { saved = subtitles.saveNow(for: model.item) }
        }
        if subtitles.heard?.kind.isApple == true { copyTrace { AppleTrace.shared.text() } }
        if isPikPak {
            cloud(.pikpak, "PikPak nghe, app dịch", "Dịch bằng Gemini hoặc Groq, dùng được bảng tên riêng")
            toggle("waveform.badge.magnifyingglass", "Nghe từ bản gốc", Binding(get: { sendsOriginal }, set: {
                sendsOriginal = $0
                model.voiceSourceChanged()
            }), "PikPak nghe tiếng của phim gốc thay cho bản nhỏ. Tốn mạng hơn")
            if subtitles.heard?.kind.isPikPak == true { copyTrace { PikPakTrace.shared.text() } }
            small("PikPak nghe cần Premium, có hạn mức mỗi tháng, gửi lên khoảng 115 MB mỗi giờ phim.")
        }
    }

    private func copyTrace(_ text: @escaping () -> String) -> some View {
        PopRow(icon: copied ? "checkmark" : "doc.on.doc", title: copied ? "Đã chép số đo" : "Chép số đo", note: "Chữ về nhanh hay chậm") {
            UIPasteboard.general.string = text()
            copied = true
        }
    }

    private var explanation: String {
        if subtitles.heard != nil { return "Phim nói tiếng Việt nên không cần dịch." }
        if subtitles.isLoading { return "Đang tải phụ đề…" }
        if subtitles.selected != nil { return subtitles.language == "vi" ? "Phụ đề này đã là tiếng Việt." : "Chưa đọc được phụ đề này." }
        return "Dịch được file phụ đề rời và phụ đề AI. Phụ đề nằm trong phim thì chỉ hiện được."
    }

    // MARK: - Bộ nghe

    @ViewBuilder private var ears: some View {
        ear(.foreign, "Nghe được nhiều thứ tiếng")
        ear(.tiny, "Nhẹ, tự nhận ra tiếng phim, không cần SenseVoice. " + SpeechModel.tinyNames)
        if AppleSpeech.isOn { ear(.apple, "Có sẵn trong iPhone, không tốn RAM của app. Nghe được \(AppleSpeech.languages.count) thứ tiếng, chọn ở Phim đang nói") }
        ear(.nano, "Ít bịa chữ nhất. Phim Nhật, Hàn, Anh, Việt; cần khoảng 1,5 GB RAM")
        ear(.haas, "Phim nào cũng nghe như tiếng Nhật, không cần SenseVoice. Đúng nhất cho hội thoại tiếng Nhật")
        ear(.moonshine, "Chỉ phim Nhật, nhẹ và nhanh nhất")
        if !ModelNews.waiting.isEmpty { small("Có bản mới: \(ModelNews.waiting). Cập nhật ở Cài đặt › Phụ đề › Mô hình nghe.") }
        small("TinyASR mỗi tiếng một gói, tải thêm ở Cài đặt › Phụ đề › Mô hình nghe. Các bộ khác: SenseVoice nhận ra tiếng phim trước, rồi app đổi sang bộ anh chọn. Đang xem thì bấm qua lại để so: máy nghe lại từ chỗ đang xem, phần đã nghe vẫn giữ.")
    }

    /// Một bộ nghe: chưa có thì bấm để tải, có rồi thì chọn và dùng luôn cho phim đang nghe.
    private func ear(_ kind: HeardFilm.Kind, _ note: String) -> some View {
        let state = kind.isReady ? .ready : SpeechModels.shared.state(kind.model)
        return PopRow(icon: "waveform", title: kind.ear, note: state == .ready ? note : SpeechScreen.text(state, kind.model),
                      isOn: picked == kind.rawValue, downloads: state != .ready) {
            whenReady(kind) {
                picked = kind.rawValue
                if model.pick(kind) { done() }
            }
        }
    }

    // MARK: - Dòng dùng chung

    /// Máy tự nghe; chưa có mô hình thì bấm để tải.
    private func hear(_ kind: HeardFilm.Kind, _ title: String, _ note: String = "", language: String = "") -> some View {
        let isOn = subtitles.heard.map { !$0.kind.isPikPak && !$0.kind.isApple && $0.isVietnamese == (language == "vi") } ?? false
        let state = kind.isReady ? .ready : SpeechModels.shared.state(kind.model)
        return PopRow(icon: language.isEmpty ? "iphone" : "text.bubble", title: title, note: state == .ready ? note : SpeechScreen.text(state, kind.model),
                      isOn: isOn, downloads: state != .ready) {
            whenReady(kind) {
                if !isOn { model.hearFilm(kind, language: language) }
                done()
            }
        }
    }

    private func whenReady(_ kind: HeardFilm.Kind, _ use: () -> Void) {
        if kind.isReady { return use() }
        switch SpeechModels.shared.state(kind.model) {
        case .ready: use()
        case .missing, .failed: SpeechModels.shared.download(kind.model)
        case .loading, .checking: break
        }
    }

    /// Máy chủ PikPak nghe hộ.
    private func cloud(_ kind: HeardFilm.Kind, _ title: String, _ note: String = "") -> some View {
        let isOn = subtitles.heard?.kind == kind
        return PopRow(icon: "cloud", title: title, note: note, isOn: isOn) {
            if !isOn { model.hearFilm(kind) }
            done()
        }
    }

    /// Máy đoán nhầm tiếng thì anh chỉ cho nó.
    private func spoken(_ heard: HeardFilm) -> some View {
        let isFixed = heard.isFixed || heard.kind.isJapanese
        let known = heard.language.isEmpty ? "" : HeardFilm.name(of: heard.language)
        return Menu {
            if !heard.kind.isApple { Button("Tự nhận") { speak("") } }
            ForEach(heard.kind.isApple ? AppleSpeech.languages : heard.kind == .tiny ? ["ja", "zh", "ko", "en", "vi", "ru", "uk"] : ["ja", "zh", "yue", "ko", "en"], id: \.self) { code in
                Button { speak(code) } label: {
                    if isFixed && heard.language == code { Label(HeardFilm.name(of: code), systemImage: "checkmark") } else { Text(HeardFilm.name(of: code)) }
                }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "globe").font(.system(size: 17, weight: .medium)).foregroundStyle(Palette.tabActive).frame(width: 24)
                Text("Phim đang nói")
                Spacer(minLength: 0)
                Text(isFixed ? known : known.isEmpty ? "đang nhận" : known + " (tự nhận)").font(.footnote).foregroundStyle(Palette.textMuted)
                Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(Palette.textMuted)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func speak(_ code: String) {
        model.speak(code)
        done()
    }

    private func toggle(_ icon: String, _ title: String, _ value: Binding<Bool>, _ note: String = "") -> some View {
        Toggle(isOn: value) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 17, weight: .medium)).foregroundStyle(Palette.tabActive).frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                    if !note.isEmpty { Text(note).font(.footnote).foregroundStyle(Palette.textMuted) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(LucianSwitch())
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .frame(minHeight: 50)
    }

    private func small(_ text: String, isBad: Bool = false) -> some View {
        Text(text).font(.footnote).foregroundStyle(isBad ? Palette.tabActive : Palette.textMuted).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12).padding(.vertical, 6)
    }

    private func go(_ to: Page) { page = to }

    @ViewBuilder private func back(_ title: String, to: Page) -> some View {
        Button {
            Motion.tick()
            go(to)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "chevron.left").font(.system(size: 16, weight: .bold)).foregroundStyle(Palette.tabActive).frame(width: 24)
                Text(title).font(.headline)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Quay lại")
        PopLine()
    }
}
