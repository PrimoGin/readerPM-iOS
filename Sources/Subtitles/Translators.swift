import Foundation
import Observation

/// Hai bộ dịch: Gemini trước, hết lượt hoặc trục trặc thì sang Groq (Sơn chốt 24/12; trước đó là Groq trước).
@MainActor
@Observable
final class Translators {
    enum Engine: String, CaseIterable, Identifiable {
        case gemini = "Gemini"
        case groq = "Groq"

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
        guard hasKey else { throw TranslateError(text: "Chưa có khoá Gemini hoặc Groq. Anh nhập trong Cài đặt nhé.", badKey: true) }
        let geminiOut = await gemini.isOut, groqOut = await groq.isOut
        var ready: [Engine] = []
        if hints[.gemini] != nil && !geminiOut { ready.append(.gemini) }
        if hints[.groq] != nil && !groqOut { ready.append(.groq) }
        return try await Self.firstWorking(ready) { [groq, gemini] engine in
            switch engine {
            case .gemini: return try await gemini.translate(context: context, lines: lines, source: source, heard: heard)
            case .groq: return try await groq.translate(context: context, lines: lines, source: source, heard: heard)
            }
        }
    }

    /// Bộ trước trục trặc thì bộ sau dịch thay. Báo lỗi nào còn chờ được, để phụ đề không dừng hẳn vì một bộ hết lượt.
    static func firstWorking(_ engines: [Engine], _ work: (Engine) async throws -> [String?]) async throws -> (lines: [String?], engine: Engine) {
        var kept: TranslateError?
        for engine in engines {
            do { return (try await work(engine), engine) } catch let error as TranslateError {
                if kept == nil || kept?.exhausted == true || kept?.badKey == true { kept = error }
            }
        }
        throw kept ?? TranslateError(text: "Đã hết lượt dịch hôm nay", exhausted: true)
    }

    private func readHint(_ engine: Engine) {
        hints[engine] = Keychain.string(engine.keyName).map { "…" + $0.suffix(4) }
    }
}
