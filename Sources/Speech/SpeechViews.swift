import SwiftUI

/// Phần "Phụ đề AI" trong bảng Phụ đề của trình phát.
struct AISubtitleRows: View {
    let model: PlayerModel
    let done: () -> Void
    @AppStorage("ai.ja") private var picked = HeardFilm.Kind.foreign.rawValue
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            row(.foreign, "Nghe phim rồi dịch", "Tiếng Trung, Nhật, Hàn, Anh, Quảng Đông")
            if let heard = model.subtitles.heard, !heard.isVietnamese, !heard.kind.isPikPak { spoken(heard) }
            row(PickedEar.vietnamese, "Phim nói tiếng Việt", "Hiện lời nói thành chữ")
            if model.item.source == .pikPak && model.item.server == nil {
                cloud(.pikpakVi, "Nhờ PikPak nghe và dịch", "PikPak dịch luôn sang tiếng Việt, không tốn lượt Gemini")
                cloud(.pikpak, "Nhờ PikPak nghe, app dịch", "Dịch bằng Gemini hoặc Groq, dùng được bảng tên riêng")
                Text("Cả hai cần PikPak Premium, có hạn mức mỗi tháng, tốn khoảng 115 MB mỗi giờ phim. Đỡ nóng máy.").font(.footnote).foregroundStyle(Palette.textMuted).padding(.vertical, 4)
            }
            Text("Nghe phim bằng").font(.footnote.weight(.semibold)).foregroundStyle(Palette.textMuted).padding(.top, 12)
            ear(.foreign, "Nghe được nhiều thứ tiếng")
            ear(.nano, "Ít bịa chữ nhất. Phim Nhật, Hàn, Anh, Việt; cần khoảng 1,5 GB RAM")
            ear(.haas, "Chỉ phim Nhật, cần khoảng 1,2 GB RAM")
            ear(.moonshine, "Chỉ phim Nhật, nhẹ và nhanh nhất")
            Text("SenseVoice nhận ra tiếng phim trước, rồi app đổi sang bộ anh chọn. Đang xem thì bấm qua lại để so: máy nghe lại từ chỗ đang xem.").font(.footnote).foregroundStyle(Palette.textMuted).padding(.vertical, 4)
            if let heard = model.subtitles.heard {
                Text(heard.status).font(.footnote).foregroundStyle(heard.problem == nil ? Palette.textMuted : Palette.tabActive).padding(.vertical, 6)
                if heard.kind.isPikPak {
                    Button(copied ? "Đã chép số đo" : "Chép số đo (chữ về nhanh hay chậm)") {
                        UIPasteboard.general.string = PikPakTrace.shared.text()
                        copied = true
                    }
                    .foregroundStyle(Palette.tabActive).frame(minHeight: 44).buttonStyle(.plain)
                }
                if heard.problem != nil {
                    Button("Thử nghe lại") { heard.retry() }.foregroundStyle(Palette.tabActive).frame(minHeight: 44).buttonStyle(.plain)
                }
            }
        }
    }

    /// Máy chủ PikPak nghe hộ.
    private func cloud(_ kind: HeardFilm.Kind, _ title: String, _ note: String) -> some View {
        let isOn = model.subtitles.heard?.kind == kind
        return Button {
            if !isOn { model.hearFilm(kind) }
            done()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(note).font(.footnote).foregroundStyle(Palette.textMuted)
                }
                Spacer()
                if isOn { Image(systemName: "checkmark").foregroundStyle(Palette.tabActive) }
            }
            .multilineTextAlignment(.leading)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// Máy đoán nhầm tiếng thì anh chỉ cho nó.
    private func spoken(_ heard: HeardFilm) -> some View {
        let isFixed = heard.isFixed || heard.kind.isJapanese
        let known = heard.language.isEmpty ? "" : HeardFilm.name(of: heard.language)
        return Menu {
            Button("Tự nhận") { speak("") }
            ForEach(["ja", "zh", "yue", "ko", "en"], id: \.self) { code in
                Button { speak(code) } label: {
                    if isFixed && heard.language == code { Label(HeardFilm.name(of: code), systemImage: "checkmark") } else { Text(HeardFilm.name(of: code)) }
                }
            }
        } label: {
            HStack {
                Text("Phim đang nói")
                Spacer()
                Text(isFixed ? known : known.isEmpty ? "đang nhận" : known + " (tự nhận)").foregroundStyle(Palette.tabActive)
                Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(Palette.tabActive)
            }
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func speak(_ code: String) {
        model.speak(code)
        done()
    }

    /// Một bộ nghe: chưa có thì bấm để tải, có rồi thì chọn và dùng luôn cho phim đang nghe.
    private func ear(_ kind: HeardFilm.Kind, _ note: String) -> some View {
        let state = SpeechModels.shared.state(kind.model)
        return Button {
            switch state {
            case .ready:
                picked = kind.rawValue
                if model.pick(kind) { done() }
            case .missing, .failed: SpeechModels.shared.download(kind.model)
            case .loading, .checking: break
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: picked == kind.rawValue ? "largecircle.fill.circle" : "circle").foregroundStyle(Palette.tabActive)
                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.ear)
                    Text(state == .ready ? note : SpeechScreen.text(state, kind.model)).font(.footnote).foregroundStyle(Palette.textMuted)
                }
                Spacer()
                if state != .ready { Image(systemName: "arrow.down.circle").foregroundStyle(Palette.tabActive) }
            }
            .multilineTextAlignment(.leading)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked == kind.rawValue ? .isSelected : [])
    }

    @ViewBuilder private func row(_ kind: HeardFilm.Kind, _ title: String, _ note: String) -> some View {
        let isOn = model.subtitles.heard.map { !$0.kind.isPikPak && $0.isVietnamese == (kind != .foreign) } ?? false
        let state = SpeechModels.shared.state(kind.model)
        Button {
            switch state {
            case .ready:
                if !isOn { model.hearFilm(kind, language: kind == .foreign ? "" : "vi") }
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
                Text("Máy nghe tiếng phim ngay trên iPhone, không gửi tiếng đi đâu. Chữ nghe được mới gửi cho Gemini hoặc Groq để dịch.")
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
