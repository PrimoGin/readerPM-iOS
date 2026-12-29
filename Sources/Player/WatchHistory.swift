import Foundation
import Observation

/// Một phim để phát, không phụ thuộc nguồn. Với NAS và phim trên máy, `fileId` và `folderId` là đường dẫn.
struct PlayItem: Codable, Hashable, Identifiable, Sendable {
    enum Source: String, Codable, Sendable { case pikPak, nas, local, web, linked, telegram }

    var source = Source.pikPak
    /// Máy NAS chứa phim, mã của mục trong `LinkedFiles`, hoặc mã link chia sẻ PikPak.
    var server: String?
    let fileId: String
    let folderId: String
    let name: String
    /// Phim bắt trên web: máy chủ hay đòi đúng trang gốc và tên trình duyệt.
    var headers: [String: String]?
    /// Phim web kiểu HLS: phát qua `HLSProxy`.
    var isHLS: Bool?
    /// Tiếng nằm ở link riêng.
    var audio: String?
    /// Phụ đề có sẵn của trang web.
    var subs: [WebSubtitle]?

    var id: String { [source.rawValue, server, fileId].compactMap { $0 }.joined(separator: ":") }
}

/// Chỗ đang xem dở của từng phim. Thời gian tính bằng mili giây.
@MainActor
@Observable
final class WatchHistory {
    struct Entry: Codable, Identifiable {
        let item: PlayItem
        var position: Int64
        var duration: Int64
        var updated: Date

        var id: String { item.id }
        var progress: Double { duration > 0 ? min(1, Double(position) / Double(duration)) : 0 }
    }

    private static let key = "watch.history"
    private static let limit = 300

    private(set) var entries: [String: Entry]

    init() {
        let saved = UserDefaults.standard.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([String: Entry].self, from: $0) }
        entries = saved ?? [:]
    }

    func latest(_ source: PlayItem.Source) -> Entry? {
        entries.values.filter { $0.item.source == source }.max { $0.updated < $1.updated }
    }

    /// Cùng luật với readerPM: dưới 15 giây thì chưa nhớ; qua 90% và còn dưới 2 phút thì coi như xem xong.
    func record(_ item: PlayItem, position: Int64, duration: Int64) {
        if duration > 0 && position > duration - 120_000 && position > duration / 10 * 9 {
            remove(item.id)
            return
        }
        guard position > 15_000 else { return }
        entries[item.id] = Entry(item: item, position: position, duration: duration, updated: Date())
        if entries.count > Self.limit, let oldest = entries.values.min(by: { $0.updated < $1.updated }) {
            entries[oldest.id] = nil
        }
        save()
    }

    /// Hoàn tác việc bỏ một phim.
    func bring(back entry: Entry) {
        entries[entry.id] = entry
        save()
    }

    func remove(_ id: String) {
        guard entries[id] != nil else { return }
        entries[id] = nil
        save()
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(entries), forKey: Self.key)
    }
}

/// "1:02:03" hoặc "4:05".
func clock(_ milliseconds: Int64) -> String {
    let s = max(0, milliseconds / 1000)
    return s >= 3600
        ? String(format: "%lld:%02lld:%02lld", s / 3600, s / 60 % 60, s % 60)
        : String(format: "%lld:%02lld", s / 60, s % 60)
}
