import SwiftUI

/// Cài đặt → Phụ đề: dịch, phụ đề AI và mô hình nghe ở một chỗ.
struct SubtitleSettings: View {
    @Environment(Translators.self) private var translators
    @AppStorage("ai.wait") private var waits = true
    @AppStorage(HeardWords.key) private var skipsSounds = true
    @AppStorage(Options.webAhead) private var webAhead = true
    @AppStorage("ai.denoise") private var denoises = true
    @AppStorage("ai.ja") private var ear = HeardFilm.Kind.foreign.rawValue

    var body: some View {
        SettingsPage(title: "Phụ đề") {
            SettingsGroup("Dịch") {
                SettingLink(icon: "character.bubble", title: "Dịch phụ đề", note: translateNote) { TranslateSettings() }
            }
            SettingsGroup("Chữ trên hình") {
                SettingLink(icon: "textformat", title: "Kiểu chữ", note: "Màu, phông, viền, bóng, nền") { SubtitleLookScreen() }
            }
            SettingsGroup("File phụ đề", note: SavedSubtitles.shown) {
                SettingLink(icon: "folder", title: "Thư mục phụ đề", note: "Xem chữ, đổi tên, gửi, xoá") { SubtitleFolderScreen() }
            }
            SettingsGroup("Phụ đề AI", note: "Cỡ chữ, vị trí, chữ sớm hay muộn: chỉnh trong bảng Phụ đề lúc đang xem phim.") {
                SettingLink(icon: "waveform", title: "Mô hình nghe", note: modelNote) { SpeechScreen() }
                SettingsLine()
                SettingChoice(icon: "ear", title: "Nghe phim bằng",
                              explanation: "Chỉ liệt kê mô hình đã tải. SenseVoice nhận ra tiếng phim trước, rồi app đổi sang bộ anh chọn nếu bộ đó nghe được tiếng ấy.",
                              options: ears, choice: $ear)
                if SpeechModels.shared.state(.denoise) == .ready {
                    SettingsLine()
                    SettingToggle(icon: "waveform.badge.minus", title: "Lọc nhạc nền", note: "Lọc nhạc và tiếng ồn khỏi lời nói trước khi nghe", isOn: $denoises)
                }
                SettingsLine()
                SettingToggle(icon: "wind", title: "Bỏ dòng chỉ có tiếng rên, thở", note: "Phim Nhật: dòng không có lời nói thì không hiện, không tốn lượt dịch. Áp dụng cho phần nghe từ lúc này", isOn: $skipsSounds)
                SettingsLine()
                SettingToggle(icon: "hourglass", title: "Chờ phụ đề khi mở và tua", note: "Phim đứng lại tới khi có sẵn khoảng một phút chữ", isOn: $waits)
                SettingsLine()
                SettingToggle(icon: "forward", title: "Nghe trước phim web",
                              note: webAhead ? "Tải trước tới 20 phút phim để nghe, chữ ít bị trễ" : "Chỉ nghe sát chỗ đang xem, đỡ tốn mạng nhưng chữ dễ trễ", isOn: $webAhead)
            }
        }
    }

    private var translateNote: String {
        let keys = Translators.Engine.allCases.filter { translators.hints[$0] != nil }.map(\.rawValue)
        return keys.isEmpty ? "Chưa nhập khoá" : "Dùng \(translators.preferred.rawValue) trước. Đã có khoá " + keys.joined(separator: ", ")
    }

    private var modelNote: String {
        if !ModelNews.waiting.isEmpty { return "Có bản mới: " + ModelNews.waiting }
        let ready = SpeechModel.allCases.filter { SpeechModels.shared.isReady($0) }
        return ready.isEmpty ? "Chưa tải mô hình nào" : "Đã tải " + ready.map(\.name).joined(separator: ", ")
    }

    private var ears: [SettingChoice<String>.Option] {
        [(HeardFilm.Kind.foreign, "Nghe được nhiều thứ tiếng"),
         (.tiny, "Nhẹ, tự nhận ra tiếng phim, không cần SenseVoice"),
         (.apple, "Có sẵn trong iPhone, nghe được \(AppleSpeech.languages.count) thứ tiếng"),
         (.nano, "Ít bịa chữ nhất. Phim Nhật, Hàn, Anh, Việt; cần khoảng 1,5 GB RAM"),
         (.haas, "Phim nào cũng nghe như tiếng Nhật, không cần SenseVoice"),
         (.moonshine, "Chỉ phim Nhật, nhẹ và nhanh nhất")]
            .filter { $0.0 == .foreign || $0.0.rawValue == ear || $0.0.isReady }
            .map { .init(value: $0.0.rawValue, name: $0.0.ear, note: $0.1) }
    }
}

/// Bộ dịch, khoá, mô hình Groq và số lượt đã gọi hôm nay.
struct TranslateSettings: View {
    @Environment(Translators.self) private var translators
    @AppStorage(Options.groqModel) private var groqModel = GroqClient.models[0]
    @State private var editing: Translators.Engine?
    @State private var today = Translators.Today()

    var body: some View {
        SettingsPage(title: "Dịch phụ đề") {
            SettingsGroup(note: "Bộ đang chọn hết lượt trong ngày hoặc hỏng khoá thì app tự dùng bộ kia.") {
                SettingChoice(icon: "character.bubble", title: "Dịch bằng",
                              options: [.init(value: .gemini, name: "Gemini", note: "Nhiều mô hình miễn phí của Google, hết bộ này sang bộ kia"),
                                        .init(value: .groq, name: "Groq", note: "Mô hình mở, trả lời nhanh")],
                              choice: Binding(get: { translators.preferred }, set: { translators.preferred = $0 }))
            }
            SettingsGroup("Gemini", note: "Số lượt là app tự đếm trên iPhone này, sang ngày mới theo giờ của Google thì tính lại.") {
                key(.gemini)
                ForEach(today.gemini, id: \.name) { model in
                    SettingsLine()
                    SettingLabel(icon: model.isOut ? "battery.0percent" : "sparkles", title: model.name,
                                 note: "Hôm nay \(model.used) trên khoảng \(model.most) lượt" + (model.isOut ? ", đã hết" : ""))
                }
            }
            SettingsGroup("Groq") {
                key(.groq)
                SettingsLine()
                SettingChoice(icon: "cpu", title: "Mô hình",
                              explanation: "Mỗi mô hình có hạn mức miễn phí riêng.",
                              options: [.init(value: GroqClient.models[0], name: "GPT-OSS 120B", note: "Mô hình có sẵn của app"),
                                        .init(value: GroqClient.models[1], name: "Qwen 3.8 27B", note: "Đổi sang khi muốn so cách dịch, hoặc GPT-OSS hết lượt")],
                              choice: $groqModel)
                SettingsLine()
                SettingLabel(icon: today.groqIsOut ? "battery.0percent" : "bolt", title: "Hôm nay \(today.groq) lượt",
                             note: today.groqIsOut ? "Đã hết hạn mức, chờ Groq mở lại" : "Miễn phí khoảng 100 lượt dịch mỗi ngày")
            }
        }
        .task { today = await translators.today() }
        .onChange(of: groqModel) {
            Task {
                await translators.groqModelChanged()
                today = await translators.today()
            }
        }
        .sheet(item: $editing, onDismiss: { Task { today = await translators.today() } }) { KeyForm(engine: $0) }
    }

    private func key(_ engine: Translators.Engine) -> some View {
        SettingButton(icon: "key", title: "Khoá " + engine.rawValue,
                      note: translators.hints[engine].map { "Đang dùng khoá \($0). Bấm để thử, đổi hoặc xoá" } ?? "Chưa nhập. Lấy miễn phí ở \(engine.keyPage)") { editing = engine }
    }
}
