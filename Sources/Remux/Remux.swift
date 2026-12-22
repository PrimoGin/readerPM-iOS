import Foundation

/// Đổi vỏ phim .ts sang .mp4 (không nén lại, hình và tiếng giữ nguyên). Phần làm việc nằm ở `ts2mp4.c`.
enum Remux {
    private final class Job: @unchecked Sendable {
        private let lock = NSLock()
        private var stopped = false
        private let meter: DownloadMeter

        init(_ meter: DownloadMeter) { self.meter = meter }

        func stop() {
            lock.lock()
            stopped = true
            lock.unlock()
        }

        /// Khác 0 là dừng.
        func step(_ share: Double) -> Int32 {
            meter.change { $0.note = "Đang đổi sang MP4 \(Int(share * 100))%" }
            lock.lock()
            defer { lock.unlock() }
            return stopped ? 1 : 0
        }
    }

    /// `false` khi kiểu hình, tiếng chưa hỗ trợ hoặc máy không đủ chỗ: giữ file .ts, vẫn xem được trong app.
    static func toMP4(_ video: URL, audio: URL?, into target: URL, meter: DownloadMeter) async throws -> Bool {
        let need = [video, audio].compactMap { $0 }.reduce(Int64(0)) { sum, file in
            sum + (((try? FileManager.default.attributesOfItem(atPath: file.path))?[.size] as? NSNumber)?.int64Value ?? 0)
        }
        // Lúc đổi, bản cũ và bản mới cùng nằm trên máy.
        do { try FileDownload.checkSpace(need) } catch { return false }

        let job = Job(meter)
        let code: Int32 = await withTaskCancellationHandler {
            await withCheckedContinuation { (done: CheckedContinuation<Int32, Never>) in
                DispatchQueue.global(qos: .userInitiated).async {
                    let code = withExtendedLifetime(job) {
                        ts2mp4(video.path, audio?.path, target.path, { context, share in
                            guard let context else { return 0 }
                            return Unmanaged<Job>.fromOpaque(context).takeUnretainedValue().step(share)
                        }, Unmanaged.passUnretained(job).toOpaque())
                    }
                    done.resume(returning: Int32(code))
                }
            }
        } onCancel: {
            job.stop()
        }
        try Task.checkCancellation()
        meter.change { $0.note = nil }
        return code == 0
    }
}
