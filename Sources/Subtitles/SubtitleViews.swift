import SwiftUI

/// Chữ phụ đề trên hình: tiếng gốc nhỏ ở trên, bản dịch to ở dưới (minh hoạ số 5).
struct SubtitleOverlay: View {
    let subtitles: SubtitleModel
    /// Nút đang hiện: nhấc chữ lên khỏi thanh tua.
    let lifted: Bool
    /// Đang xem phụ đề do VLC vẽ: khỏi hiện câu mẫu.
    var isInside = false

    @Environment(\.verticalSizeClass) private var height

    var body: some View {
        let style = SubtitleStyle.shared
        let usual: CGFloat = height == .compact ? 22 : 18
        // Hai bản cùng lúc thì chữ nhỏ lại một chút.
        let big = usual * CGFloat(style.size) * (subtitles.isComparing ? 0.85 : 1)
        GeometryReader { space in
            let raised = 14 + CGFloat(style.height) * space.size.height
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                if subtitles.isComparing {
                    let words = subtitles.translated.isEmpty ? subtitles.original : subtitles.translated
                    line(words.isEmpty ? "" : "A  " + words, size: big, isMain: true)
                    line(subtitles.secondText.isEmpty ? "" : "B  " + subtitles.secondText, size: big, isMain: true, look: Self.other)
                } else if subtitles.translated.isEmpty {
                    line(subtitles.original.isEmpty && style.isTrying && !isInside ? "Chữ phụ đề mẫu" : subtitles.original, size: big, isMain: true)
                } else {
                    if subtitles.showsOriginal { line(subtitles.original, size: big * 0.72, isMain: false) }
                    line(subtitles.translated, size: big, isMain: true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 24)
            .padding(.bottom, max(lifted ? 112 : 14, raised))
        }
        .animation(.easeOut(duration: 0.2), value: lifted)
        .allowsHitTesting(false)
    }

    /// Bản B: cùng kiểu, chữ vàng; anh đang dùng chữ vàng thì bản B trắng.
    private static var other: SubtitleLook {
        var look = SubtitleStyle.shared.look
        look.color = look.color == 0xFFE45C ? 0xFFFFFF : 0xFFE45C
        return look
    }

    @ViewBuilder private func line(_ text: String, size: CGFloat, isMain: Bool, look: SubtitleLook? = nil) -> some View {
        if !text.isEmpty { SubtitleLine(text: text, size: size, heavy: isMain, look: look ?? SubtitleStyle.shared.look) }
    }
}

/// Nội dung bảng "Phụ đề" trong trình phát.
struct SubtitlePanel: View {
    let model: PlayerModel
    let search: () -> Void
    let folder: () -> Void
    let names: () -> Void
    let done: () -> Void
    @State private var opensLook = false

    var body: some View {
        @Bindable var subtitles = model.subtitles
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                row("Tắt", selected: subtitles.selected == nil && subtitles.heard == nil && model.subtitleTrack == -1) {
                    model.selectSubtitle(-1)
                    done()
                }

                if !subtitles.choices.isEmpty {
                    header("File phụ đề rời")
                    if subtitles.canCompare {
                        link(subtitles.isComparing ? "Thôi so sánh, giữ bản A" : "So sánh hai bản", "rectangle.split.1x2") { subtitles.toggleCompare() }
                    }
                    if subtitles.isComparing {
                        if subtitles.selected != nil { link("Đổi chỗ A và B", "arrow.up.arrow.down") { subtitles.swap() } }
                        Text("Hiện hai bản cùng lúc: A chữ thường, B chữ \(SubtitleStyle.shared.look.color == 0xFFE45C ? "trắng" : "vàng"). Bấm một file để đổi bản B.")
                            .font(.footnote)
                            .foregroundStyle(Palette.textMuted)
                            .padding(.vertical, 4)
                    }
                    ForEach(subtitles.choices) { choice in
                        row(choice.name, detail: choice.detail, selected: subtitles.selected == choice.id,
                            mark: !subtitles.isComparing ? nil : subtitles.selected == choice.id ? "A" : subtitles.second == choice.id ? "B" : nil) {
                            let stays = subtitles.isComparing
                            subtitles.choose(choice.id)
                            if !stays { done() }
                        }
                        .contextMenu {
                            if choice.savedFile != nil {
                                Button("Xoá phụ đề này", systemImage: "trash", role: .destructive) {
                                    subtitles.removeSaved(choice)
                                }
                            }
                        }
                    }
                }

                let inside = model.subtitleTracks.filter { $0.id != -1 }
                if !inside.isEmpty {
                    header("Có sẵn trong phim")
                    ForEach(inside) { track in
                        row(track.name, selected: subtitles.selected == nil && subtitles.heard == nil && track.id == model.subtitleTrack) {
                            model.selectSubtitle(track.id)
                            done()
                        }
                    }
                }

                if subtitles.choices.isEmpty && inside.isEmpty {
                    Text("Phim này chưa có phụ đề nào.")
                        .font(.subheadline)
                        .foregroundStyle(Palette.textMuted)
                        .padding(.vertical, 8)
                }

                header("Phụ đề AI")
                AISubtitleRows(model: model, done: done)

                header("Thêm phụ đề")
                link("Tìm trên SubtitleCat", "magnifyingglass", search)
                link("Mở thư mục phụ đề", "folder", folder)

                if model.showsSubtitle {
                    header("Chữ sớm hay muộn")
                    SubtitleOffsetRow(subtitles: subtitles)
                    header("Cỡ và chỗ của chữ")
                    SubtitleStyleRows(isInside: model.showsInsideSubtitle)
                    DisclosureGroup(isExpanded: $opensLook) { SubtitleLookRows(isInside: model.showsInsideSubtitle) } label: {
                        Text("Kiểu chữ: màu, viền, bóng, nền").frame(minHeight: 48)
                    }
                    .tint(Palette.tabActive)
                }

                header("Dịch")
                if subtitles.isTranslatedByPikPak {
                    Text("PikPak đang dịch phim này.").font(.footnote).foregroundStyle(Palette.textMuted).padding(.vertical, 6)
                    Toggle("Hiện cả tiếng gốc", isOn: $subtitles.showsOriginal).frame(minHeight: 48)
                } else if subtitles.canTranslate {
                    Toggle("Dịch sang tiếng Việt", isOn: $subtitles.translates).frame(minHeight: 48)
                    if subtitles.translates {
                        Toggle("Hiện cả tiếng gốc", isOn: $subtitles.showsOriginal).frame(minHeight: 48)
                        Button(action: names) {
                            Label(subtitles.names.isEmpty ? "Bảng tên riêng" : "Bảng tên riêng (\(subtitles.names.count))", systemImage: "character.book.closed")
                                .foregroundStyle(Palette.tabActive)
                                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    Text(explanation)
                        .font(.footnote)
                        .foregroundStyle(Palette.textMuted)
                        .padding(.vertical, 6)
                }
                if let note = subtitles.note {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(Palette.tabActive)
                        .padding(.vertical, 6)
                }
            }
            .tint(Palette.accentButton)
            .padding(.bottom, 16)
        }
    }

    private var explanation: String {
        if model.subtitles.heard != nil { return "Phim nói tiếng Việt nên không cần dịch." }
        if model.subtitles.isLoading { return "Đang tải phụ đề…" }
        if model.subtitles.selected != nil {
            return model.subtitles.language == "vi" ? "Phụ đề này đã là tiếng Việt." : "Chưa đọc được phụ đề này."
        }
        return "Dịch được file phụ đề rời và phụ đề AI. Phụ đề nằm trong phim thì chỉ hiện được."
    }

    private func header(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Palette.textMuted)
            .padding(.top, 14)
            .padding(.bottom, 2)
    }

    private func link(_ text: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(text, systemImage: icon)
                .foregroundStyle(Palette.tabActive)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func row(_ text: String, detail: String = "", selected: Bool, mark: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(text).multilineTextAlignment(.leading).lineLimit(3)
                    if !detail.isEmpty { Text(detail).font(.footnote).foregroundStyle(Palette.textMuted).multilineTextAlignment(.leading).lineLimit(2) }
                }
                Spacer()
                if let mark {
                    Text(mark).font(.subheadline.weight(.bold)).foregroundStyle(mark == "A" ? .white : Color(hex: 0x2A2105))
                        .frame(width: 26, height: 26).background(mark == "A" ? Palette.accentButton : Color(hex: 0xFFE45C), in: Circle())
                        .accessibilityLabel("Bản " + mark)
                } else if selected { Image(systemName: "checkmark").foregroundStyle(Palette.tabActive) }
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Màn nhập khoá Gemini hoặc Groq.
struct KeyForm: View {
    let engine: Translators.Engine

    @Environment(Translators.self) private var translators
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var busy = false
    @State private var message: String?
    @State private var work: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(engine == .groq
                        ? "Mỗi ngày khoảng 100 lượt dịch miễn phí."
                        : "Dùng lần lượt các mô hình miễn phí của Google. Đoạn dài dùng bản dịch hay nhất, câu lẻ dùng bản Lite cho nhanh.")
                        .foregroundStyle(Palette.textMuted)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Khoá \(engine.rawValue)").font(.footnote.weight(.semibold))
                        SecureField("", text: $key, prompt: Text(translators.hints[engine].map { "Đang dùng khoá \($0)" }
                            ?? "Dán khoá vào đây").foregroundStyle(Palette.textMuted))
                            .modifier(FieldBox())
                    }
                    Text("Lấy khoá miễn phí ở \(engine.keyPage). Khoá chỉ lưu trong Keychain của iPhone này.")
                        .font(.footnote)
                        .foregroundStyle(Palette.textMuted)
                    if let message { Text(message).font(.subheadline) }
                    Button(action: save) {
                        HStack(spacing: 10) {
                            if busy { ProgressView().tint(.white) }
                            Text(busy ? "Đang thử…" : key.isEmpty ? "Thử khoá" : "Lưu và thử")
                                .font(.body.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Palette.accentButton, in: RoundedRectangle(cornerRadius: 14))
                        .foregroundStyle(.white)
                    }
                    .disabled(busy || (key.isEmpty && translators.hints[engine] == nil))
                    if translators.hints[engine] != nil {
                        Button("Xoá khoá") {
                            Task {
                                do {
                                    try await translators.setKey("", for: engine)
                                    message = "Đã xoá khoá."
                                } catch { message = error.localizedDescription }
                            }
                        }
                        .foregroundStyle(Palette.tabActive)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .disabled(busy)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.text)
                .padding(20)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle(engine.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } } }
        }
        .tint(Palette.tabActive)
        .onDisappear { work?.cancel() }
    }

    private func save() {
        busy = true
        message = nil
        work = Task {
            do {
                if !key.isEmpty {
                    try await translators.setKey(key, for: engine)
                    key = ""
                }
                message = try await translators.test(engine)
            } catch {
                message = errorText(error)
            }
            busy = false
        }
    }
}
