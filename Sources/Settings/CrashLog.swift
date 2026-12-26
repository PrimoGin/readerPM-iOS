import MetricKit
import SwiftUI

/// Ghi lại lần app văng gần nhất để anh chép gửi đi. Chỉ nằm trên máy.
final class CrashLog: NSObject, MXMetricManagerSubscriber {
    static let shared = CrashLog()
    static let file = URL.applicationSupportDirectory.appending(path: "loi-gan-nhat.txt")

    static func start() {
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        // Giữ gọn: quá nhiều thì chỉ để lại lần cuối.
        if let text = try? String(contentsOf: file, encoding: .utf8), text.utf8.count > 60_000, let last = text.range(of: "\n=== ", options: .backwards) {
            try? String(text[last.lowerBound...].prefix(30_000)).write(to: file, atomically: true, encoding: .utf8)
        }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        crashlog_start(file.path, "readerPM iOS Bản \(version) · iOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        // Lỗi của Objective-C có lời giải thích; tín hiệu SIGABRT theo sau thì không.
        NSSetUncaughtExceptionHandler { CrashLog.add("\($0.name.rawValue): \($0.reason ?? "")") }
        MXMetricManager.shared.add(shared)
    }

    /// iOS tự báo ở lần mở sau, có cả những lần app không kịp ghi.
    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for crash in payloads.flatMap({ $0.crashDiagnostics ?? [] }) {
            let parts = [crash.terminationReason, crash.exceptionType.map { "loại \($0)" }, crash.signal.map { "tín hiệu \($0)" }, crash.virtualMemoryRegionInfo]
            Self.add("iOS báo app văng ở Bản \(crash.metaData.applicationBuildVersion): " + parts.compactMap { $0 }.joined(separator: " · "))
        }
    }

    private static func add(_ line: String) {
        guard let out = try? FileHandle(forWritingTo: file) else { return }
        defer { try? out.close() }
        _ = try? out.seekToEnd()
        try? out.write(contentsOf: Data("\n=== \(Int(Date().timeIntervalSince1970))\n\(line)\n".utf8))
    }

    /// Nhật ký với giờ đọc được; trống là chưa văng lần nào.
    static func text() -> String {
        guard let raw = try? String(contentsOf: file, encoding: .utf8) else { return "" }
        return raw.split(separator: "\n", omittingEmptySubsequences: true).map { line in
            guard line.hasPrefix("=== "), let seconds = TimeInterval(line.dropFirst(4)) else { return String(line) }
            return "=== " + Date(timeIntervalSince1970: seconds).formatted(date: .numeric, time: .standard)
        }
        .joined(separator: "\n")
    }

    /// Chỉ xoá ruột, vì phần bắt lỗi đang mở sẵn file này.
    static func clear() {
        guard let out = try? FileHandle(forWritingTo: file) else { return }
        try? out.truncate(atOffset: 0)
        try? out.close()
    }
}

struct CrashLogScreen: View {
    @State private var text = ""
    @State private var copied = false

    var body: some View {
        SettingsPage(title: "Log lỗi gần nhất") {
            if text.isEmpty {
                Text("Chưa có lần nào app tự tắt vì lỗi.").foregroundStyle(Palette.textMuted).padding(.top, 20)
            } else {
                HStack(spacing: 12) {
                    Button(copied ? "Đã chép" : "Sao chép") {
                        UIPasteboard.general.string = text
                        copied = true
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Palette.accentButton, in: Capsule())
                    Button("Xoá") {
                        CrashLog.clear()
                        text = ""
                    }
                    .frame(minWidth: 90, minHeight: 48)
                    .background(Palette.thumb, in: Capsule())
                }
                .font(.body.weight(.semibold))
                .buttonStyle(.plain)
                Text(text).font(.caption2.monospaced()).textSelection(.enabled)
            }
        }
        .onAppear { text = CrashLog.text() }
    }
}
