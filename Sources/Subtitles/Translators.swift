import Foundation
import Observation

/// Hai bộ dịch, anh chọn một (Sơn chốt 24/12). Chỉ tự sang bộ kia khi bộ đang chọn hết lượt trong ngày hoặc khoá
/// không dùng được; trục trặc nhất thời thì chờ, để khỏi phí 100 lượt một ngày của Groq.
@MainActor
@Observable
final class Translators {
    enum Engine: String, CaseIterable, Identifiable {
        case gemini = "Gemini"
        case groq = "Groq"
        /// Bộ dịch của iPhone chỉ đi với "iPhone dịch sang tiếng Việt", không có khoá nên không nằm trong danh sách chọn.
        case apple = "iPhone"

        static let allCases: [Engine] = [.gemini, .groq]
        var id: String { rawValue }
        fileprivate var keyName: String { self == .groq ? GroqClient.keyName : GeminiClient.keyName }
        var keyPage: String { self == .groq ? "console.groq.com/keys" : "aistudio.google.com/apikey" }
    }

    /// Bốn ký tự cuối của khoá đã nhập, để nhận ra ("…a1b2").
    private(set) var hints: [Engine: String] = [:]

    var preferred = UserDefaults.standard.string(forKey: "translate.engine").flatMap { Engine(rawValue: $0) } ?? .gemini {
        didSet {
            UserDefaults.standard.set(preferred.rawValue, forKey: "translate.engine")
            edition += 1
        }
    }
    /// Tăng mỗi lần đổi khoá, đổi bộ dịch hay mô hình: phim đang ngừng dịch thấy vậy thì thử lại ngay.
    @ObservationIgnored private(set) var edition = 0

    @ObservationIgnored private let groq = GroqClient()
    @ObservationIgnored private let gemini = GeminiClient()

    init() { for engine in Engine.allCases { readHint(engine) } }

    var hasKey: Bool { !hints.isEmpty }

    /// Lượt gọi hôm nay của hai bộ dịch.
    struct Today {
        var gemini: [(name: String, used: Int, most: Int, isOut: Bool)] = []
        var groq = 0
        var groqIsOut = false
    }

    func today() async -> Today {
        Today(gemini: await gemini.today, groq: await groq.usedToday, groqIsOut: await groq.isOut)
    }

    /// Đổi mô hình Groq thì hạn mức tính riêng, cho gọi lại.
    func groqModelChanged() async {
        await groq.keyChanged()
        edition += 1
    }

    /// Chuỗi trống là xoá khoá.
    func setKey(_ text: String, for engine: Engine) async throws {
        let key = text.trimmingCharacters(in: .whitespacesAndNewlines)
        try Keychain.set(key.isEmpty ? nil : key, for: engine.keyName)
        if engine == .groq { await groq.keyChanged() } else { await gemini.keyChanged() }
        readHint(engine)
        edition += 1
    }

    /// Dịch thử một câu; trả về câu để hiện.
    func test(_ engine: Engine) async throws -> String {
        let line = ["Where have you been all this time?"]
        switch engine {
        case .groq:
            let out = try await groq.translate(context: [], lines: line, source: "en", heard: false)
            return "Dùng được. Câu thử: “\((out[0] ?? "").trimmingCharacters(in: .whitespaces))”"
        case .gemini:
            let models = try await gemini.findModels()
            let out = try await gemini.translate(context: [], lines: line, source: "en", heard: false)
            return "Dùng được. Câu thử: “\(out[0] ?? "")”\nMô hình: \(models)"
        case .apple:
            return try await AppleTranslate.shared.translate(line, from: "en")[0] ?? ""
        }
    }

    func translate(context: [TranslateContext], lines: [String], source: String,
                   heard: Bool, names: [FixedName] = []) async throws -> (lines: [String?], engine: Engine) {
        guard hasKey else { throw TranslateError(text: "Chưa có khoá Gemini hoặc Groq. Anh nhập trong Cài đặt nhé.", badKey: true) }
        let geminiOut = await gemini.isOut, groqOut = await groq.isOut
        let ready = [preferred, preferred == .gemini ? .groq : .gemini].filter { engine in
            hints[engine] != nil && !(engine == .gemini ? geminiOut : groqOut)
        }
        return try await Self.firstWorking(ready) { [groq, gemini] engine in
            switch engine {
            case .gemini: return try await gemini.translate(context: context, lines: lines, source: source, heard: heard, names: names)
            case .groq: return try await groq.translate(context: context, lines: lines, source: source, heard: heard, names: names)
            case .apple: return try await AppleTranslate.shared.translate(lines, from: source)
            }
        }
    }

    /// Bộ trước hết lượt hoặc hỏng khoá thì bộ sau dịch thay; lỗi nào còn chờ được thì báo ra để thử lại sau.
    static func firstWorking(_ engines: [Engine], _ work: (Engine) async throws -> [String?]) async throws -> (lines: [String?], engine: Engine) {
        var kept: TranslateError?
        for engine in engines {
            do { return (try await work(engine), engine) } catch let error as TranslateError {
                guard error.exhausted || error.badKey else { throw error }
                kept = error
            }
        }
        throw kept ?? TranslateError(text: "Đã hết lượt dịch hôm nay", exhausted: true)
    }

    private func readHint(_ engine: Engine) {
        hints[engine] = Keychain.string(engine.keyName).map { "…" + $0.suffix(4) }
    }
}
