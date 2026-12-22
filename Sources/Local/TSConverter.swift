import Foundation
import Observation

/// Đổi các file .ts cũ trong thư mục readerPM sang .mp4.
@MainActor
@Observable
final class TSConverter {
    static let shared = TSConverter()

    private(set) var working: String?
    private(set) var note: String?
    var message: String?

    func convert(_ path: String, keepsOld: Bool, done: @escaping @MainActor () -> Void) {
        guard working == nil else {
            message = "App đang đổi file khác, anh chờ xong rồi bấm lại nhé."
            return
        }
        let source = LocalFiles.url(path)
        working = source.lastPathComponent
        note = "Đang bắt đầu"
        ScreenAwake.set(.converting, true)
        let meter = DownloadMeter()
        let watcher = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(400))
                if let now = meter.now.note { note = now }
            }
        }
        Task {
            defer {
                watcher.cancel()
                working = nil
                note = nil
                ScreenAwake.set(.converting, false)
                done()
            }
            let temp = URL.temporaryDirectory.appending(path: UUID().uuidString + ".mp4")
            defer { try? FileManager.default.removeItem(at: temp) }
            let sound = LocalFiles.soundFile(for: source)
            let hasSound = FileManager.default.fileExists(atPath: sound.path)
            do {
                guard try await Remux.toMP4(source, audio: hasSound ? sound : nil, into: temp, meter: meter) else {
                    message = "Chưa đổi được “\(source.lastPathComponent)”: máy thiếu chỗ, hoặc phim có kiểu tiếng app chưa hỗ trợ. File .ts giữ nguyên."
                    return
                }
                let folder = source.deletingLastPathComponent()
                let name = source.deletingPathExtension().lastPathComponent
                var spot = folder.appending(path: name + ".mp4")
                var n = 2
                while FileManager.default.fileExists(atPath: spot.path) {
                    spot = folder.appending(path: "\(name) \(n).mp4")
                    n += 1
                }
                try FileManager.default.moveItem(at: temp, to: spot)
                // Chỉ xoá bản cũ khi bản mới đã nằm đúng chỗ.
                if !keepsOld { try LocalFiles.remove(path) }
                message = "Đã đổi xong: “\(spot.lastPathComponent)”."
            } catch {
                message = errorText(error) ?? "Bị ngắt."
            }
        }
    }
}
