import SwiftUI

/// Màn Cài đặt › Mô hình nghe.
struct SpeechScreen: View {
    @AppStorage("ai.denoise") private var denoises = true
    @State private var removing: SpeechModel?
    @State private var asking = false
    @State private var answer = ""

    private var models: SpeechModels { .shared }

    static func text(_ state: SpeechModels.State, _ model: SpeechModel) -> String {
        switch state {
        case .missing: return "Chưa tải. Bấm để tải " + PikPakFile.sizeText(model.transfer)
        case let .loading(share): return "Đang tải \(Int(share * 100))% của " + PikPakFile.sizeText(model.transfer)
        case .checking: return "Đang kiểm file"
        case .ready: return "Đã tải"
        case let .failed(why): return why + " Bấm để thử lại."
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Máy nghe tiếng phim ngay trên iPhone, không gửi tiếng đi đâu. Chữ nghe được mới gửi cho Gemini hoặc Groq để dịch.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.textMuted)
                news
                ForEach(SpeechModel.allCases) { card($0) }
                Text("Giữ app mở khi đang tải. Tải dở thì lần sau tải tiếp từ chỗ đó.")
                    .font(.footnote)
                    .foregroundStyle(Palette.textMuted)
            }
            .foregroundStyle(Palette.text)
            .padding(16)
        }
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("Mô hình nghe")
        .task { await ask() }
        .navigationBarTitleDisplayMode(.inline)
        .asksToDelete($removing, title: { "Xoá \($0.name)?" }, message: { _ in "Muốn dùng lại thì phải tải lại." }) { models.remove($0) }
    }

    /// Hỏi danh sách bản mới: tự hỏi khi mở màn này, muốn hỏi lại thì bấm.
    private var news: some View {
        HStack(spacing: 12) {
            Text(asking ? "Đang hỏi bản mới" : answer).font(.footnote).foregroundStyle(Palette.textMuted)
            Spacer()
            if asking { ProgressView().tint(Palette.accent) } else { button("Kiểm tra bản mới", Palette.thumb) { Task { await ask() } } }
        }
        .frame(minHeight: 44)
    }

    private func ask() async {
        guard !asking else { return }
        asking = true
        let before = ModelNews.askedAt
        _ = await ModelNews.check(now: true)
        asking = false
        if ModelNews.askedAt == before { answer = "Chưa hỏi được, anh kiểm tra mạng rồi thử lại." } else {
            answer = ModelNews.waiting.isEmpty ? "Các mô hình đã tải đều là bản mới nhất." : "Có bản mới: \(ModelNews.waiting)"
        }
    }

    private func card(_ model: SpeechModel) -> some View {
        let state = models.state(model)
        let update = models.update(model), version = (models.editions[model] ?? model.newest).name
        return VStack(alignment: .leading, spacing: 10) {
            Text(version.isEmpty ? model.name : model.name + " " + version).font(.body.weight(.semibold))
            Text(model.use).font(.subheadline).foregroundStyle(Palette.textMuted)
            if let update, state == .ready {
                Text("Có bản \(update.name)" + (update.note.isEmpty ? "" : ": " + update.note) + ". Tải \(PikPakFile.sizeText(update.transfer)), xong mới thay bản cũ.")
                    .font(.subheadline).foregroundStyle(Palette.tabActive)
            } else if let new = ModelNews.needsApp(model), models.isReady(model) {
                Text("Có bản \(new), cần lên bản app mới hơn mới dùng được.").font(.subheadline).foregroundStyle(Palette.tabActive)
            }
            if case let .loading(share) = state { ProgressView(value: share).tint(Palette.accent) }
            if model == .denoise && state == .ready {
                Toggle("Dùng khi nghe", isOn: $denoises).toggleStyle(LucianSwitch())
            }
            HStack {
                Text(Self.text(state, model)).font(.footnote).foregroundStyle(Palette.textMuted)
                Spacer()
                switch state {
                case .ready:
                    if update != nil { button("Cập nhật", Palette.accentButton) { models.download(model) } }
                    button("Xoá", Palette.thumb) { removing = model }
                case .loading: button("Dừng", Palette.thumb) { models.cancel(model) }
                case .checking: ProgressView()
                case .missing, .failed: button("Tải", Palette.accentButton) { models.download(model) }
                }
            }
        }
        .padding(16)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
    }

    private func button(_ text: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink(on: color)).padding(.horizontal, 20).frame(minHeight: 44)
                .background(color, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
