import SwiftUI
import UIKit

enum AppInfo {
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    static let page = "https://github.com/PrimoGin/readerPM-iOS"

    /// Icon app như trên màn hình chính.
    static var icon: UIImage? {
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        let files = (icons?["CFBundlePrimaryIcon"] as? [String: Any])?["CFBundleIconFiles"] as? [String]
        return files?.last.flatMap { UIImage(named: $0) }
    }

    struct Release: Equatable {
        let number: Int
        let notes: String
        let page: URL
    }

    /// Đọc câu trả lời của GitHub về bản phát hành mới nhất; thẻ có dạng `ban-12`.
    static func release(_ data: Data) -> Release? {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = o["tag_name"] as? String, tag.hasPrefix("ban-"), let number = Int(tag.dropFirst(4)) else { return nil }
        // Chỉ mở trang trong kho của app, không theo link lạ trong câu trả lời.
        guard let page = URL(string: "\(page)/releases/tag/ban-\(number)") else { return nil }
        return Release(number: number, notes: (o["body"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines), page: page)
    }

    static func latest() async throws -> Release {
        guard let url = URL(string: "https://api.github.com/repos/PrimoGin/readerPM-iOS/releases/latest") else { throw URLError(.badURL) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200, let found = release(data) else { throw NasError("GitHub trả lỗi \(status), anh thử lại sau.") }
        return found
    }
}

/// Thẻ trên cùng của Cài đặt: bản đang dùng và nút hỏi bản mới. Chỉ hỏi khi anh bấm.
struct VersionCard: View {
    @AppStorage("app.checked") private var checked = 0.0
    @State private var working = false
    @State private var found: AppInfo.Release?
    @State private var note: String?
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                AppIcon(size: 58)
                VStack(alignment: .leading, spacing: 3) {
                    Text("readerPM").font(.title3.bold())
                    Text("Bản \(AppInfo.version) · iOS \(UIDevice.current.systemVersion)").font(.subheadline).foregroundStyle(Palette.textMuted)
                }
                Spacer(minLength: 0)
            }
            if let found {
                Text("Có Bản \(found.number)").font(.body.weight(.semibold)).foregroundStyle(Palette.tabActive)
                if !found.notes.isEmpty { Text(found.notes).font(.footnote).foregroundStyle(Palette.textMuted).lineLimit(12) }
            } else {
                Text(note ?? (checked > 0 ? "Kiểm tra lần cuối " + Date(timeIntervalSince1970: checked).formatted(.dateTime.day().month().hour().minute())
                                          : "App không tự hỏi bản mới, anh bấm khi cần"))
                    .font(.footnote).foregroundStyle(Palette.textMuted)
            }
            Button { if let found { openURL(found.page) } else { check() } } label: {
                HStack(spacing: 10) {
                    if working { ProgressView() }
                    Text(found != nil ? "Mở trang tải" : working ? "Đang hỏi GitHub…" : "Kiểm tra bản mới").font(.body.weight(.semibold))
                }
                .frame(maxWidth: .infinity, minHeight: 46)
                .accentPlate(in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(working)
        }
        .padding(16)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 24))
    }

    private func check() {
        working = true
        note = nil
        Task {
            do {
                let latest = try await AppInfo.latest()
                checked = Date().timeIntervalSince1970
                if latest.number > Int(AppInfo.version) ?? 0 { found = latest } else { note = "Anh đang dùng bản mới nhất." }
            } catch { note = errorText(error) }
            working = false
        }
    }
}

struct AppIcon: View {
    let size: CGFloat

    var body: some View {
        Group {
            if let icon = AppInfo.icon {
                Image(uiImage: icon).resizable().scaledToFill()
            } else {
                Image(systemName: "play.rectangle.fill").font(.system(size: size * 0.45)).foregroundStyle(Palette.accent2)
            }
        }
        .frame(width: size, height: size)
        .background(Palette.surfaceRaised)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Giới thiệu: ai làm, dựa trên gì, giấy phép.
struct AboutScreen: View {
    private struct Source: Identifiable {
        let name: String, note: String, link: String
        var id: String { name }
    }

    private static let libraries = [
        Source(name: "VLCKit (VideoLAN)", note: "Trình phát · LGPL 2.1", link: "https://code.videolan.org/videolan/VLCKit"),
        Source(name: "TDLib (Telegram)", note: "Telegram · Boost 1.0", link: "https://github.com/tdlib/td"),
        Source(name: "AMSMB2, libsmb2", note: "NAS SMB · LGPL 2.1", link: "https://github.com/amosavian/AMSMB2"),
        Source(name: "BKAI bkai-gipformer-rs (Đại học Bách khoa Hà Nội)", note: "Nghe tiếng Việt · CC BY-NC 4.0, chỉ dùng phi thương mại · nền là GipFormer 1.5 của G-Group AI Lab", link: "https://huggingface.co/bkai-foundation-models/bkai-gipformer-rs"),
        Source(name: "TinyASR (Telegram)", note: "Bộ nghe nhẹ, nhận ra tiếng phim · Apache 2.0", link: "https://github.com/dkaraush/tinyasr"),
        Source(name: "sherpa-onnx (k2-fsa)", note: "Nghe tiếng ra chữ · Apache 2.0", link: "https://github.com/k2-fsa/sherpa-onnx"),
        Source(name: "ONNX Runtime (Microsoft)", note: "Chạy mô hình · MIT", link: "https://github.com/microsoft/onnxruntime"),
        Source(name: "Lucian UX/UI Prompt (Seokwoooo)", note: "Mẫu giao diện và chuyển động · MIT", link: "https://lucianlabs.dev/uxui-prompt/"),
        Source(name: "Python", note: "Chạy yt-dlp · PSF", link: "https://www.python.org"),
        Source(name: "Readability (Mozilla)", note: "Chế độ đọc · Apache 2.0", link: "https://github.com/mozilla/readability"),
        Source(name: "Be Vietnam Pro, Nunito, Lora, Oswald, Patrick Hand", note: "Phông phụ đề · SIL OFL 1.1", link: "https://openfontlicense.org"),
        Source(name: "WhisperJAV", note: "Ý tưởng dọn chữ nghe tiếng Nhật · MIT", link: "https://github.com/meizhong986/WhisperJAV"),
        Source(name: "yt-dlp", note: "Lấy phim từ trang web · Unlicense", link: "https://github.com/yt-dlp/yt-dlp"),
    ]

    private static let models = [
        Source(name: "SenseVoice Small (Alibaba)", note: "Nghe tiếng Trung, Anh, Nhật, Hàn, Quảng Đông", link: "https://github.com/FunAudioLLM/SenseVoice"),
        Source(name: "VietASR Zipformer (ĐH Giao thông Thượng Hải, Tencent AI Lab)", note: "Nghe tiếng Việt", link: "https://arxiv.org/abs/2505.21527"),
        Source(name: "Moonshine (Moonshine AI)", note: "Nghe tiếng Nhật · Moonshine Community License, không dùng để kinh doanh", link: "https://github.com/moonshine-ai/moonshine"),
        Source(name: "Các mô hình khác", note: "Haas-ja v1.5 (Third Intelligence, Apache 2.0), Cohere Transcribe 2 Nano, DPDFNet, lấy từ kho của sherpa-onnx", link: "https://github.com/k2-fsa/sherpa-onnx/releases"),
        Source(name: "Silero VAD (Silero)", note: "Tìm đoạn có tiếng nói · MIT", link: "https://github.com/snakers4/silero-vad"),
    ]

    var body: some View {
        SettingsPage(title: "Giới thiệu") {
            VStack(spacing: 6) {
                AppIcon(size: 104)
                Text("readerPM").font(.title.bold()).padding(.top, 8)
                Text("Bản \(AppInfo.version)").foregroundStyle(Palette.textMuted)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            SettingsGroup("Build bởi") { row(Source(name: "PrimoGin", note: "github.com/PrimoGin/readerPM-iOS", link: AppInfo.page)) }
            group("Dựa trên", Self.libraries)
            group("Mô hình AI", Self.models)
        }
    }

    private func group(_ title: String, _ all: [Source]) -> some View {
        SettingsGroup(title) {
            ForEach(all) { source in
                row(source)
                if source.id != all.last?.id { SettingsLine() }
            }
        }
    }

    @ViewBuilder private func row(_ source: Source) -> some View {
        if let url = URL(string: source.link) {
            Link(destination: url) {
                HStack(spacing: 10) {
                    SettingLabel(icon: "shippingbox", title: source.name, note: source.note)
                    Image(systemName: "arrow.up.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.textMuted).accessibilityHidden(true)
                }
            }
            .buttonStyle(.plain)
        }
    }
}
