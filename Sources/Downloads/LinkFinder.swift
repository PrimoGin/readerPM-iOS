import UIKit
import WebKit

/// Link phim hết hạn giữa lúc tải: mở lại đúng trang đó trong một thẻ ẩn, chờ trang tự đưa link mới, rồi chỉ nhận
/// link nào khớp với phần đã tải. Không bắt được thì trả về `nil`, anh tự mở trang như trước.
@MainActor
enum LinkFinder {
    struct Link {
        let url: URL
        let audio: URL?
        let headers: [String: String]
    }

    /// Vết của lần tìm gần nhất, chỉ để bài thử in ra. Không chứa địa chỉ đầy đủ.
    private(set) static var trace: [String] = []

    static func find(_ page: URL, for job: DownloadJob, patience: Double = 30) async -> Link? {
        trace = []
        guard UIApplication.shared.applicationState != .background else {
            trace.append("app ở nền")
            return nil
        }
        let tab = BrowserTab(browser: nil)
        tab.open(page)
        guard let web = tab.web else { return nil }
        // Trang không nằm trong cửa sổ thì iOS cho nó ngủ. Đặt dưới cùng, giao diện của app che kín.
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }.first
        web.isUserInteractionEnabled = false
        web.accessibilityElementsHidden = true
        window?.insertSubview(web, at: 0)
        defer { tab.sleep() }

        var tried = Set<URL>()
        func check() async -> Link? {
            for link in tab.videos.flatMap({ links(of: $0, job.kind) }) where tried.insert(link.url).inserted {
                WebCookies.forget()
                let good = await fits(link, job)
                trace.append((good ? "khớp " : "không khớp ") + link.url.lastPathComponent)
                if good { return link }
                if Task.isCancelled { return nil }
            }
            return nil
        }

        let until = Date().addingTimeInterval(patience)
        while Date() < until {
            if let link = await check() { return link }
            do { try await Task.sleep(for: .milliseconds(500)) } catch { return nil }
        }
        trace.append("hết giờ: trang \(tab.failure ?? (tab.isLoading ? "đang mở" : "đã mở")), thấy \(tab.videos.count) video: "
            + tab.videos.map { "\($0.kind) \($0.detail) \($0.refused ?? 0) \($0.playlist != nil)" }.joined(separator: "; "))
        await tab.readWithYtDlp()
        return Task.isCancelled ? nil : await check()
    }

    private static func fits(_ link: Link, _ job: DownloadJob) async -> Bool {
        if job.kind == .hls { return await HLSDownload.matches(link.url, link.headers, folder: job.folder) }
        guard job.size > 0, let head = try? await DownloadNet.head(link.url, link.headers) else { return false }
        return head.size == job.size
    }

    private static func links(of video: FoundVideo, _ kind: DownloadJob.Kind) -> [Link] {
        guard !video.isProtected, video.refused == nil else { return [] }
        switch (video.kind, kind) {
        case (.hls, .hls):
            guard let list = video.playlist else { return [] } // còn đang đọc danh sách
            var out = video.copy.map { [Link(url: $0, audio: list.variants.first?.audio, headers: video.headers)] } ?? []
            out += list.variants.map { Link(url: $0.url, audio: $0.audio, headers: video.headers) }
            return out.isEmpty ? [Link(url: video.url, audio: nil, headers: video.headers)] : out
        case (.file, .file):
            if video.choices.isEmpty { return [Link(url: video.url, audio: nil, headers: video.headers)] }
            return video.choices.compactMap { choice in
                URL(string: choice.url).map { Link(url: $0, audio: URL(string: choice.audio), headers: choice.headers) }
            }
        default: return []
        }
    }
}
