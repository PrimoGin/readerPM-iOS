import SwiftUI

/// Phần "Phụ đề AI" trong bảng Phụ đề của trình phát.
struct AISubtitleRows: View {
    let model: PlayerModel
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            row(.foreign, "Nghe phim rồi dịch", "Tiếng Trung, Nhật, Hàn, Anh, Quảng Đông")
            row(.vietnamese, "Phim nói tiếng Việt", "Hiện lời nói thành chữ")
            if let heard = model.subtitles.heard {
                Text(heard.status).font(.footnote).foregroundStyle(heard.problem == nil ? Palette.textMuted : Palette.tabActive).padding(.vertical, 6)
                if heard.problem != nil {
                    Button("Thử nghe lại") { heard.retry() }.foregroundStyle(Palette.tabActive).frame(minHeight: 44).buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder private func row(_ kind: HeardFilm.Kind, _ title: String, _ note: String) -> some View {
        let isOn = model.subtitles.heard?.kind == kind
        let state = SpeechModels.shared.state(kind.model)
        Button {
            switch state {
            case .ready:
                if !isOn { model.hearFilm(kind) }
                done()
            case .missing, .failed: SpeechModels.shared.download(kind.model)
            case .loading, .checking: break
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(state == .ready ? note : SpeechScreen.text(state, kind.model)).font(.footnote).foregroundStyle(Palette.textMuted)
                }
                Spacer()
                if isOn { Image(systemName: "checkmark").foregroundStyle(Palette.tabActive) }
                if state != .ready { Image(systemName: "arrow.down.circle").foregroundStyle(Palette.tabActive) }
            }
            .multilineTextAlignment(.leading)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Màn Cài đặt › Mô hình nghe.
struct SpeechScreen: View {
    @AppStorage("ai.denoise") private var denoises = true
    @State private var removing: SpeechModel?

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
                Text("Máy nghe tiếng phim ngay trên iPhone, không gửi tiếng đi đâu. Chữ nghe được mới gửi cho Groq hoặc Gemini để dịch.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.textMuted)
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
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Xoá \(removing?.name ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { model in
            Button("Xoá", role: .destructive) { models.remove(model) }
            Button("Huỷ", role: .cancel) {}
        } message: { _ in Text("Muốn dùng lại thì phải tải lại.") }
    }

    private func card(_ model: SpeechModel) -> some View {
        let state = models.state(model)
        return VStack(alignment: .leading, spacing: 10) {
            Text(model.name).font(.body.weight(.semibold))
            Text(model.use).font(.subheadline).foregroundStyle(Palette.textMuted)
            if case let .loading(share) = state { ProgressView(value: share).tint(Palette.accent) }
            if model == .denoise && state == .ready {
                Toggle("Dùng khi nghe", isOn: $denoises).tint(Palette.accentButton)
            }
            HStack {
                Text(Self.text(state, model)).font(.footnote).foregroundStyle(Palette.textMuted)
                Spacer()
                switch state {
                case .ready: button("Xoá", Palette.thumb) { removing = model }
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
            Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 20).frame(minHeight: 44)
                .background(color, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
