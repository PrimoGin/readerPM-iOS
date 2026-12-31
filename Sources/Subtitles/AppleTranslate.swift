import Observation
import SwiftUI
import Translation

/// Bộ dịch có sẵn của iPhone (iOS 26 trở lên): chạy trên máy, không cần khoá, không tính lượt. Dịch từng câu, không đọc câu trước
/// như Gemini. Gói ngôn ngữ do iOS tải, lần đầu iOS tự hỏi.
@MainActor
@Observable
final class AppleTranslate {
    static let shared = AppleTranslate()

    /// Tiếng cần tải gói; `AppleTranslateHost` thấy thì mở bảng hỏi tải của iOS.
    fileprivate(set) var wants: String?
    @ObservationIgnored private var asked: Set<String> = []
    @ObservationIgnored private var kept: (code: String, session: Any)?

    /// Anh vừa bật lại: được hỏi tải thêm lần nữa.
    func restart() { asked = [] }

    static func language(_ code: String) -> Locale.Language {
        switch code {
        case "zh": return Locale.Language(identifier: "zh-Hans")
        case "yue", "yu": return Locale.Language(identifier: "zh-Hant")
        default: return Locale.Language(identifier: code)
        }
    }

    func translate(_ lines: [String], from code: String) async throws -> [String?] {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let source = Self.language(code), target = Locale.Language(identifier: "vi"), trace = AppleTrace.shared
            switch await LanguageAvailability().status(from: source, to: target) {
            case .installed: break
            case .unsupported:
                trace.note("bộ dịch không có cặp \(code) sang vi", once: "không có")
                throw TranslateError(text: "Bộ dịch của iPhone chưa dịch được \(HeardFilm.name(of: code)) sang tiếng Việt.", badKey: true)
            default:
                if asked.insert(code).inserted {
                    trace.note("hỏi tải gói dịch \(code) sang vi")
                    wants = code
                }
                throw TranslateError(text: wants == nil ? "Chưa có gói dịch của iPhone. Tắt rồi bật lại “iPhone dịch sang tiếng Việt” để tải."
                                                        : "Cần gói dịch của iPhone: bấm tải trong bảng vừa hiện.", retry: 5)
            }
            let session: TranslationSession
            if let kept, kept.code == code, let old = kept.session as? TranslationSession { session = old } else {
                session = TranslationSession(installedSource: source, target: target)
                kept = (code, session)
            }
            let began = Date()
            do {
                let asks = lines.enumerated().map { TranslationSession.Request(sourceText: $1, clientIdentifier: String($0)) }
                var out = [String?](repeating: nil, count: lines.count)
                for answer in try await session.translations(from: asks) {
                    if let i = answer.clientIdentifier.flatMap({ Int($0) }), out.indices.contains(i) { out[i] = answer.targetText.trimmingCharacters(in: .whitespacesAndNewlines) }
                }
                trace.note("câu dịch đầu tiên", once: "dịch")
                trace.translated(lines.count, Date().timeIntervalSince(began))
                return out
            } catch is CancellationError { throw CancellationError() } catch {
                kept = nil
                trace.note("lỗi bộ dịch: \((error as NSError).domain) \((error as NSError).code)")
                throw TranslateError(text: "Bộ dịch của iPhone báo lỗi: " + error.localizedDescription, retry: 5)
            }
        }
        #endif
        throw TranslateError(text: "Bộ dịch của iPhone cần iOS 26 trở lên.", badKey: true)
    }

    fileprivate func finished(_ error: Error?) {
        AppleTrace.shared.note(error.map { "chưa tải được gói dịch: \(($0 as NSError).domain) \(($0 as NSError).code)" } ?? "có gói dịch")
        wants = nil
    }
}

extension View {
    /// Đặt ở màn đang xem phim: iOS chỉ cho mở bảng tải gói dịch từ một màn đang hiện.
    @ViewBuilder func asksForAppleTranslate() -> some View {
        if #available(iOS 18.0, *) { background(AppleTranslateHost()) } else { self }
    }
}

@available(iOS 18.0, *)
private struct AppleTranslateHost: View {
    @State private var setup: TranslationSession.Configuration?

    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .accessibilityHidden(true)
            .translationTask(setup) { session in
                do {
                    try await session.prepareTranslation()
                    AppleTranslate.shared.finished(nil)
                } catch { AppleTranslate.shared.finished(error) }
            }
            .onChange(of: AppleTranslate.shared.wants, initial: true) { _, code in
                guard let code else { return }
                let new = TranslationSession.Configuration(source: AppleTranslate.language(code), target: Locale.Language(identifier: "vi"))
                if setup == nil || setup?.source != new.source { setup = new } else { setup?.invalidate() }
            }
    }
}
