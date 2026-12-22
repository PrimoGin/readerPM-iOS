import Foundation
import Observation

/// Hai bộ dịch: Groq trước, hết lượt hoặc phải chờ lâu thì sang Gemini (Sơn chốt 22/12).
@MainActor
@Observable
final class Translators {
    enum Engine: String, CaseIterable, Identifiable {
        case groq = "Groq"
        case gemini = "Gemini"

        var id: String { rawValue }
        fileprivate var keyName: String { self == .groq ? GroqClient.keyName : GeminiClient.keyName }
        var keyPage: String { self == .groq ? "console.groq.com/keys" : "aistudio.google.com/apikey" }
    }

    /// Bốn ký tự cuối của khoá đã nhập, để nhận ra ("…a1b2").
    private(set) var hints: [Engine: String] = [:]

    @ObservationIgnored private let groq = GroqClient()
    @ObservationIgnored private let gemini = GeminiClient()

    init() { for engine in Engine.allCases { readHint(engine) } }

    var hasKey: Bool { !hints.isEmpty }

    /// Chuỗi trống là xoá khoá.
    func setKey(_ text: String, for engine: Engine) async throws {
        let key = text.trimmingCharacters(in: .whitespacesAndNewlines)
        try Keychain.set(key.isEmpty ? nil : key, for: engine.keyName)
        if engine == .groq { await groq.keyChanged() } else { await gemini.keyChanged() }
        readHint(engine)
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
        }
    }

    func translate(context: [TranslateContext], lines: [String], source: String,
                   heard: Bool) async throws -> (lines: [String?], engine: Engine) {
        let groqOut = await groq.isOut, geminiOut = await gemini.isOut
        let geminiReady = hints[.gemini] != nil && !geminiOut
        if hints[.groq] != nil && !groqOut {
            do {
                return (try await groq.translate(context: context, lines: lines, source: source, heard: heard), .groq)
            } catch let error as TranslateError {
                guard geminiReady, error.exhausted || error.badKey || error.retry > 8 else { throw error }
            }
        }
        if geminiReady {
            return (try await gemini.translate(context: context, lines: lines, source: source, heard: heard), .gemini)
        }
        if hasKey { throw TranslateError(text: "Đã hết lượt dịch hôm nay", exhausted: true) }
        throw TranslateError(text: "Chưa có khoá Groq hoặc Gemini. Anh nhập trong Cài đặt nhé.", badKey: true)
    }

    private func readHint(_ engine: Engine) {
        hints[engine] = Keychain.string(engine.keyName).map { "…" + $0.suffix(4) }
    }
}
