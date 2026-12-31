import CryptoKit
import SwiftUI

/// Một tên riêng và cách viết anh muốn trong bản dịch.
struct FixedName: Codable, Hashable, Identifiable, Sendable {
    var original: String
    var vietnamese: String

    var id: String { original.lowercased() }
}

/// Bảng tên riêng khi dịch, mỗi thư mục phim một bảng nên mọi tập dùng chung. Gửi kèm trong lời dặn bộ dịch.
enum NameList {
    static let most = 200
    private static let folder = URL.applicationSupportDirectory.appending(path: "ten-rieng")

    /// Phim web không có thư mục nên dùng chung một bảng; Telegram thì theo từng cuộc trò chuyện.
    static func key(_ item: PlayItem) -> String {
        [item.source.rawValue, item.server ?? "", item.folderId].joined(separator: "|")
    }

    private static func file(_ key: String) -> URL {
        folder.appending(path: SHA256.hash(data: Data(key.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined() + ".json")
    }

    static func load(_ key: String) -> [FixedName] {
        (try? Data(contentsOf: file(key))).flatMap { try? JSONDecoder().decode([FixedName].self, from: $0) } ?? []
    }

    static func save(_ names: [FixedName], _ key: String) throws {
        guard !names.isEmpty else {
            try? FileManager.default.removeItem(at: file(key))
            return
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(names).write(to: file(key), options: .atomic)
    }

    /// Thêm một tên, hoặc thay tên đang sửa (`editing`), tên đã có thì thay tại chỗ. `nil` là bảng đã đầy.
    static func put(_ new: FixedName, in names: [FixedName], editing: String? = nil) -> [FixedName]? {
        let place = names.firstIndex { $0.id == editing ?? new.id }
        var out = names.filter { $0.id != new.id && $0.id != editing }
        guard out.count < most else { return nil }
        out.insert(new, at: min(place ?? 0, out.count))
        return out
    }

    /// Bảng dài thì chỉ gửi những tên có mặt trong đoạn đang dịch, cho nhẹ lượt.
    static func needed(_ names: [FixedName], in texts: [String]) -> [FixedName] {
        guard names.count > 40 else { return names }
        let all = texts.joined(separator: "\n")
        return names.filter { all.localizedCaseInsensitiveContains($0.original) }
    }

    /// Câu thêm vào lời dặn; trống khi không có tên nào.
    static func order(_ names: [FixedName]) -> String {
        guard !names.isEmpty,
              let data = try? JSONEncoder().encode(Dictionary(names.map { ($0.original, $0.vietnamese) }, uniquingKeysWith: { $1 })) else { return "" }
        return " The viewer has fixed how these names and terms must be written in the translation, as JSON of original to Vietnamese; "
            + "always use exactly these, also when the original is misheard or spelled a little differently: " + String(decoding: data, as: UTF8.self) + "."
    }
}

/// Màn sửa bảng tên riêng, mở từ bảng Phụ đề.
struct NameListSheet: View {
    let subtitles: SubtitleModel

    @Environment(\.dismiss) private var dismiss
    @State private var names: [FixedName] = []
    @State private var original = ""
    @State private var vietnamese = ""
    @State private var editing: String?
    @State private var sample: (original: String, translated: String) = ("", "")
    @State private var error: String?
    @FocusState private var focus: Field?

    private enum Field { case original, vietnamese }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Tên gốc trong phụ đề", text: $original)
                        .focused($focus, equals: .original)
                        .submitLabel(.next)
                        .onSubmit { focus = .vietnamese }
                    TextField("Tên tiếng Việt anh muốn", text: $vietnamese)
                        .focused($focus, equals: .vietnamese)
                        .submitLabel(.done)
                        .onSubmit { add() }
                    Button(editing == nil ? "Thêm tên" : "Lưu tên này") { add() }
                        .disabled(clean(original).isEmpty || clean(vietnamese).isEmpty || (editing == nil && names.count >= NameList.most))
                } footer: {
                    Text("Ví dụ 李逍遥 là Lý Tiêu Dao. Bảng này dùng cho mọi phim cùng thư mục.")
                }
                .autocorrectionDisabled()
                if !sample.original.isEmpty {
                    Section("Câu vừa xem, giữ tay để chép tên") {
                        Text(sample.original).textSelection(.enabled)
                        if !sample.translated.isEmpty { Text(sample.translated).foregroundStyle(Palette.textMuted).textSelection(.enabled) }
                    }
                }
                Section(names.isEmpty ? "Chưa có tên nào" : "\(names.count) tên") {
                    ForEach(names) { name in
                        Button { edit(name) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(name.vietnamese)
                                Text(name.original).font(.footnote).foregroundStyle(Palette.textMuted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .foregroundStyle(Palette.text)
                    }
                    .onDelete { names.remove(atOffsets: $0) }
                }
                if let error { Text(error).foregroundStyle(Palette.tabActive) }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("Bảng tên riêng")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Huỷ") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Xong", action: save) }
            }
        }
        .tint(Palette.tabActive)
        .onAppear {
            names = subtitles.names
            sample = subtitles.lastSeen
        }
    }

    private func clean(_ text: String) -> String {
        String(text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces).prefix(80))
    }

    /// `false` khi bảng đã đầy, tên đang gõ vẫn còn trong ô.
    @discardableResult
    private func add() -> Bool {
        let new = FixedName(original: clean(original), vietnamese: clean(vietnamese))
        guard !new.original.isEmpty, !new.vietnamese.isEmpty else { return true }
        guard let all = NameList.put(new, in: names, editing: editing) else {
            error = "Bảng đã đủ \(NameList.most) tên. Anh xoá bớt, hoặc xoá tên đang gõ."
            return false
        }
        names = all
        error = nil
        original = ""
        vietnamese = ""
        editing = nil
        focus = .original
        return true
    }

    private func edit(_ name: FixedName) {
        editing = name.id
        original = name.original
        vietnamese = name.vietnamese
        focus = .vietnamese
    }

    private func save() {
        // Gõ dở mà bấm Xong thì tính luôn tên đó.
        guard add() else { return }
        do {
            try subtitles.setNames(names)
            dismiss()
        } catch { self.error = errorText(error) ?? "Chưa lưu được." }
    }
}
