import SwiftUI

/// Một dòng ở màn Mô hình nghe: một mô hình, hoặc cả họ TinyASR (mỗi tiếng một gói).
enum SpeechRow: String, CaseIterable, Identifiable {
    case haas, senseVoice, vietnamese, moonshine, nano, tiny, denoise

    var id: String { rawValue }

    var models: [SpeechModel] {
        switch self {
        case .haas: return [.haas]
        case .senseVoice: return [.senseVoice]
        case .vietnamese: return [.vietnamese]
        case .moonshine: return [.moonshine]
        case .nano: return [.nano]
        case .tiny: return SpeechModel.tinies
        case .denoise: return [.denoise]
        }
    }

    var note: String {
        switch self {
        case .haas: return "Phim Nhật, đúng nhất cho hội thoại"
        case .senseVoice: return "Trung, Anh, Nhật, Hàn, Quảng Đông"
        case .vietnamese: return "Phim nói tiếng Việt"
        case .moonshine: return "Phim Nhật, nhẹ và nhanh nhất"
        case .nano: return "Nhật, Hàn, Anh, Việt. Ít bịa chữ, nặng"
        case .tiny: return "Nhẹ, tự nhận ra tiếng phim"
        case .denoise: return "Lọc nhạc nền trước khi nghe"
        }
    }
}

/// Màn Cài đặt › Mô hình nghe: mỗi mô hình một dòng, bấm vào có trang riêng.
struct SpeechScreen: View {
    /// Mở theo biến chứ không gắn link vào dòng: tải xong dòng nhảy sang nhóm "Đã tải", link nằm trong dòng sẽ tự đóng trang.
    @State private var opened: SpeechRow?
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
        let had = SpeechRow.allCases.filter { $0.models.contains(where: models.isReady) }
        SettingsPage(title: "Mô hình nghe") {
            news
            if !had.isEmpty { group("Đã tải", had) }
            if had.count < SpeechRow.allCases.count {
                group("Chưa tải", SpeechRow.allCases.filter { !had.contains($0) },
                      note: "Máy nghe tiếng phim ngay trên iPhone, không gửi tiếng đi đâu. Chữ nghe được mới gửi cho Gemini hoặc Groq để dịch.")
            }
        }
        .navigationDestination(item: $opened) { SpeechModelScreen(row: $0) }
        .task { await ask() }
        #if DEBUG
        .task {
            // Bài thử mở thẳng trang một mô hình: `-mo-hinh haas`.
            if let one = UserDefaults.standard.string(forKey: "mo-hinh").flatMap(SpeechRow.init) { opened = one }
        }
        #endif
    }

    private func group(_ title: String, _ rows: [SpeechRow], note: String? = nil) -> some View {
        SettingsGroup(title, note: note) {
            ForEach(rows) { one in
                row(one)
                if one != rows.last { Divider().overlay(Palette.border) }
            }
        }
    }

    private func row(_ one: SpeechRow) -> some View {
        let states = one.models.map(models.state)
        let newer = one.models.filter { models.update($0) != nil && models.state($0) == .ready }
        let failed = states.contains { if case .failed = $0 { true } else { false } }
        return HStack(spacing: 10) {
            Button { opened = one } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title(one))
                        Text(failed ? "Tải bị hỏng, bấm vào để xem" : one.note).font(.footnote).foregroundStyle(failed ? Palette.tabActive : Palette.textMuted)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if newer.isEmpty { Text(value(one, states)).font(.footnote).monospacedDigit().foregroundStyle(Palette.textMuted).fixedSize() }
                    if newer.isEmpty { chevron }
                }
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("model-" + one.rawValue)
            if !newer.isEmpty {
                SpeechPill(text: "Cập nhật", color: Palette.accentButton) { newer.forEach(models.download) }
                chevron
            }
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.textMuted).accessibilityHidden(true)
    }

    private func title(_ one: SpeechRow) -> String {
        if one == .tiny { return "TinyASR" }
        let model = one.models[0]
        return model.title(models.editions[model] ?? model.newest)
    }

    /// Bên phải mỗi dòng: đang tải tới đâu, nặng bao nhiêu, hay đã có.
    private func value(_ one: SpeechRow, _ states: [SpeechModels.State]) -> String {
        for state in states {
            if case let .loading(share) = state { return "Đang tải \(Int(share * 100))%" }
            if state == .checking { return "Đang kiểm file" }
        }
        let count = one.models.filter(models.isReady).count
        if one == .tiny { return count == 0 ? "\(one.models.count) gói tiếng" : "\(count) trên \(one.models.count) gói" }
        return count > 0 ? "" : PikPakFile.sizeText(one.models[0].transfer)
    }

    /// Hỏi danh sách bản mới: tự hỏi khi mở màn này, muốn hỏi lại thì bấm.
    private var news: some View {
        HStack(spacing: 12) {
            Text(asking ? "Đang hỏi bản mới" : answer).font(.footnote).foregroundStyle(Palette.textMuted)
            Spacer()
            if asking { ProgressView().tint(Palette.accent) } else { SpeechPill(text: "Kiểm tra bản mới", color: Palette.thumb) { Task { await ask() } } }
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
}

/// Trang riêng của một mô hình; TinyASR thì mỗi gói tiếng một thẻ.
struct SpeechModelScreen: View {
    let row: SpeechRow
    @AppStorage("ai.denoise") private var denoises = true
    @State private var removing: SpeechModel?

    private var models: SpeechModels { .shared }

    var body: some View {
        SettingsPage(title: row == .tiny ? "TinyASR" : row.models[0].shortName) {
            if row == .tiny {
                Text("Mỗi tiếng một gói, tải gói nào nghe được tiếng đó. App tự nhận ra tiếng phim, không cần SenseVoice.").font(.subheadline).foregroundStyle(Palette.textMuted)
            }
            ForEach(row.models) { part($0) }
            Text("Giữ app mở khi đang tải. Tải dở thì lần sau tải tiếp từ chỗ đó.").font(.footnote).foregroundStyle(Palette.textMuted).padding(.horizontal, 4)
        }
        .asksToDelete($removing, title: { "Xoá \($0.name)?" }, message: { _ in "Muốn dùng lại thì phải tải lại." }) { models.remove($0) }
    }

    private func part(_ model: SpeechModel) -> some View {
        let state = models.state(model), update = models.update(model), now = models.editions[model]
        return VStack(alignment: .leading, spacing: 12) {
            if row == .tiny { Text(model.name).font(.body.weight(.semibold)) }
            Text(model.use).font(.subheadline).foregroundStyle(row == .tiny ? Palette.textMuted : Palette.text)
            if let now {
                fact("Trên máy", PikPakFile.sizeText(now.parts.reduce(0) { $0 + $1.size }))
                if !now.name.isEmpty { fact("Bản", now.name + (update == nil ? ", mới nhất" : "")) }
            } else { fact("Dung lượng tải", PikPakFile.sizeText(model.transfer)) }
            if let update {
                Text("Có bản \(update.name)" + (update.note.isEmpty ? "" : ": " + update.note) + ". Tải \(PikPakFile.sizeText(update.transfer)), xong mới thay bản cũ.")
                    .font(.subheadline).foregroundStyle(Palette.tabActive)
            } else if let new = ModelNews.needsApp(model), now != nil {
                Text("Có bản \(new), cần lên bản app mới hơn mới dùng được.").font(.subheadline).foregroundStyle(Palette.tabActive)
            }
            switch state {
            case let .loading(share):
                ProgressView(value: share).tint(Palette.accent)
                Text(SpeechScreen.text(state, model)).font(.footnote).monospacedDigit().foregroundStyle(Palette.textMuted)
            case .checking: Text("Đang kiểm file").font(.footnote).foregroundStyle(Palette.textMuted)
            case let .failed(why): Text(why).font(.footnote).foregroundStyle(Palette.tabActive)
            case .missing, .ready: EmptyView()
            }
            if model == .denoise && now != nil { Toggle("Dùng khi nghe", isOn: $denoises).toggleStyle(LucianSwitch()) }
            HStack(spacing: 10) {
                Spacer()
                switch state {
                case .ready:
                    SpeechPill(text: "Xoá khỏi máy", color: Palette.thumb) { removing = model }
                    if update != nil { SpeechPill(text: "Cập nhật", color: Palette.accentButton) { models.download(model) } }
                case .loading: SpeechPill(text: "Dừng", color: Palette.thumb) { models.cancel(model) }
                case .checking: ProgressView()
                case .missing: SpeechPill(text: "Tải", color: Palette.accentButton) { models.download(model) }
                case .failed: SpeechPill(text: "Tải lại", color: Palette.accentButton) { models.download(model) }
                }
            }
        }
        .padding(16)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
    }

    private func fact(_ name: String, _ value: String) -> some View {
        HStack {
            Text(name)
            Spacer()
            Text(value).foregroundStyle(Palette.textMuted)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}

private struct SpeechPill: View {
    let text: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink(on: color)).padding(.horizontal, 18).frame(minHeight: 44)
                .background(color, in: Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
    }
}
