import UIKit
import UniformTypeIdentifiers

/// App được ký bằng mã nào. Mở thẳng file gốc cần mã ký trùng với mã app: iOS cấp quyền theo mã app nhưng kiểm theo mã ký,
/// lệch nhau thì bấm "Open" trong bảng chọn file không có gì xảy ra. Lúc đó chỉ còn cách nhận bản chép.
enum AppSignature {
    /// "com.sonhoang.readerpm.ios"; `nil` khi không đọc được, "*" khi ký dùng chung cho mọi app.
    static let signedId: String? = {
        guard let file = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"), let data = try? Data(contentsOf: file) else { return nil }
        return id(in: data)
    }()

    static func id(in profile: Data) -> String? {
        guard let from = profile.range(of: Data("<?xml".utf8)), let to = profile.range(of: Data("</plist>".utf8), in: from.lowerBound..<profile.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: profile[from.lowerBound..<to.upperBound], format: nil) as? [String: Any],
              let full = (plist["Entitlements"] as? [String: Any])?["application-identifier"] as? String, let dot = full.firstIndex(of: ".") else { return nil }
        return String(full[full.index(after: dot)...])
    }

    /// Chắc chắn trùng mới mở thẳng file gốc; không rõ thì chép cho chắc ăn.
    static var opensInPlace: Bool {
        #if targetEnvironment(simulator)
        return !UserDefaults.standard.bool(forKey: "chi-chep")
        #else
        return signedId == Bundle.main.bundleIdentifier
        #endif
    }
}

/// Bảng chọn file của hệ thống. Nhận bản chép (nằm trong thư mục tạm của app) thì kiểu ký nào cũng chạy.
@MainActor
final class FilePicker: NSObject, UIDocumentPickerDelegate {
    private static var current: FilePicker?
    private var answer: CheckedContinuation<[URL], Never>?

    /// Trống khi anh bấm đóng.
    static func pick(_ types: [UTType] = [.item], many: Bool = false, copies: Bool = true) async -> [URL] {
        guard current == nil, var top = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController else { return [] }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        let mine = FilePicker(), picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: copies)
        picker.allowsMultipleSelection = many
        picker.delegate = mine
        current = mine
        defer { current = nil }
        return await withCheckedContinuation { answer in
            mine.answer = answer
            top.present(picker, animated: true)
        }
    }

    private func finish(_ files: [URL]) {
        answer?.resume(returning: files)
        answer = nil
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { finish(urls) }
    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish([]) }
}
