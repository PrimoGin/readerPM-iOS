import Foundation
import UIKit

/// Nhật ký mạng của trình duyệt, chỉ nằm trên máy: máy chủ nào, hỏi tên miền ở đâu, nối bao lâu, hỏng vì gì.
/// Chỉ ghi tên máy chủ; không ghi đường dẫn trang, cookie hay nội dung.
final class NetLog: @unchecked Sendable {
    static let shared = NetLog()

    /// Quá cỡ này thì bỏ phần cũ, giữ lại `keep` byte mới nhất.
    private static let limit = 400_000
    private static let keep = 300_000
    static let file = URL.applicationSupportDirectory.appending(path: "nhat-ky-mang.txt")

    private let queue = DispatchQueue(label: "readerpm.netlog", qos: .utility)
    // Những biến dưới chỉ đụng tới trên `queue`.
    private var data = Data()
    private var isLoaded = false
    private var saving = false
    private var day = ""
    private let clock = DateFormatter()
    private let calendar = DateFormatter()

    private init() {
        for (f, format) in [(clock, "HH:mm:ss.SSS"), (calendar, "dd/MM/yyyy")] {
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = format
        }
    }

    static var isOn: Bool {
        get { UserDefaults.standard.object(forKey: "net.log") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "net.log") }
    }

    func add(_ line: String) {
        guard Self.isOn else { return }
        let now = Date()
        queue.async {
            self.load()
            let today = self.calendar.string(from: now)
            if today != self.day {
                self.day = today
                self.data.append(Data("--- \(today)\n".utf8))
            }
            self.data.append(Data("\(self.clock.string(from: now)) \(line)\n".utf8))
            if self.data.count > Self.limit { self.data = Self.tail(self.data, Self.keep) }
            guard !self.saving else { return }
            self.saving = true
            self.queue.asyncAfter(deadline: .now() + 2) { self.save() }
        }
    }

    /// Ghi ra đĩa ngay, trước khi app ngủ.
    func flush() { queue.async { self.save() } }

    func clear() {
        queue.async {
            self.isLoaded = true
            self.data = Data()
            self.day = ""
            self.save()
        }
    }

    /// Phần mới nhất, tối đa `size` byte.
    func text(_ size: Int = .max) async -> String {
        await withCheckedContinuation { done in
            queue.async {
                self.load()
                self.save()
                done.resume(returning: String(decoding: Self.tail(self.data, size), as: UTF8.self))
            }
        }
    }

    private func load() {
        guard !isLoaded else { return }
        isLoaded = true
        data = (try? Data(contentsOf: Self.file)) ?? Data()
    }

    private func save() {
        saving = false
        guard isLoaded else { return }
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? data.write(to: Self.file, options: .atomic)
    }

    private static func tail(_ d: Data, _ size: Int) -> Data {
        guard d.count > size else { return d }
        let part = d.suffix(size)
        // Bỏ dòng đầu bị cắt dở.
        return Data(part.firstIndex(of: 10).map { part[part.index(after: $0)...] } ?? part)
    }

    /// Mấy dòng đầu khi chép gửi đi: bản app, bản iOS, cách nối đang chọn.
    @MainActor static var heading: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        let s = WebTunnel.shared.setting
        return "Nhật ký mạng readerPM iOS · Bản \(version) · iOS \(UIDevice.current.systemVersion)\n"
            + "Tách gói: \(s.cuts ? s.cut.rawValue : "tắt") · DNS: \(SecureDNS.named(s.dns)?.name ?? "của máy")"
            + " · Tự vượt chặn: \(s.rescues ? "bật" : "tắt") · Mạng: \(WebTunnel.shared.networkName)\n"
    }
}
