import WebKit

/// File do chính trang tạo ra (blob:, data:) hoặc chỉ có sau khi gửi biểu mẫu: không xin lại bằng link được nên để WebKit
/// tải. File có link thường thì vẫn đi đường của tab Tải về, vì ở đó tải tiếp được.
@MainActor
final class WebDownloads: NSObject, WKDownloadDelegate {
    static let shared = WebDownloads()

    private var works: [ObjectIdentifier: (download: WKDownload, name: String, file: URL)] = [:]
    /// Nơi hiện lời nhắc.
    weak var browser: BrowserModel?

    var isBusy: Bool { !works.isEmpty }

    func take(_ download: WKDownload, for browser: BrowserModel?) {
        self.browser = browser
        download.delegate = self
        works[ObjectIdentifier(download)] = (download, "", URL.temporaryDirectory)
    }

    private func say(_ text: String) { browser?.notice = BrowserModel.Notice(text: text) }

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
        let name = DownloadManager.safe(suggestedFilename.isEmpty ? "Tệp" : suggestedFilename)
        let folder = URL.temporaryDirectory.appending(path: "tai-trang").appending(path: UUID().uuidString)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: name)
        works[ObjectIdentifier(download)] = (download, name, file)
        say("Đang tải “\(name)”.")
        return file
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let work = works.removeValue(forKey: ObjectIdentifier(download)) else { return }
        do {
            try FileManager.default.moveItem(at: work.file, to: LocalFiles.freeSpot(work.name))
            say("Đã tải xong “\(work.name)”, nằm ở Thư viện → Trên máy.")
        } catch { say("Chưa cất được “\(work.name)”: \(errorText(error) ?? "lỗi lạ")") }
        try? FileManager.default.removeItem(at: work.file.deletingLastPathComponent())
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        guard let work = works.removeValue(forKey: ObjectIdentifier(download)) else { return }
        try? FileManager.default.removeItem(at: work.file.deletingLastPathComponent())
        guard (error as NSError).code != NSURLErrorCancelled else { return }
        say("Tải “\(work.name)” chưa được: \(errorText(error) ?? "bị ngắt")")
    }
}
