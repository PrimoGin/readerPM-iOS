import SwiftUI

/// Chữ phụ đề trên hình: tiếng gốc nhỏ ở trên, bản dịch to ở dưới (minh hoạ số 5).
struct SubtitleOverlay: View {
    let subtitles: SubtitleModel
    /// Nút đang hiện: nhấc chữ lên khỏi thanh tua.
    let lifted: Bool
    /// Đang xem phụ đề do VLC vẽ: khỏi hiện câu mẫu.
    var isInside = false
    /// Phía trên thanh tua còn một hàng nút (lặp đoạn): nhấc chữ lên thêm.
    var extra: CGFloat = 0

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
            .padding(.bottom, max(lifted ? 112 + extra : 14, raised))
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
                            if busy { ProgressView() }
                            Text(busy ? "Đang thử…" : key.isEmpty ? "Thử khoá" : "Lưu và thử")
                                .font(.body.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .accentPlate(in: RoundedRectangle(cornerRadius: 14))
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
