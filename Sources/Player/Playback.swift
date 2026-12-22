import Foundation
import Observation

/// Mở và đóng trình phát từ bất cứ màn nào.
@MainActor
@Observable
final class Playback {
    private(set) var current: PlayerModel?
    let history = WatchHistory()

    @ObservationIgnored private let catalog: Catalog
    @ObservationIgnored private let translators: Translators

    init(catalog: Catalog, translators: Translators) {
        self.catalog = catalog
        self.translators = translators
    }

    /// `folder`: mọi mục cùng thư mục, để có "Tập kế" và phụ đề rời; bỏ trống thì trình phát tự hỏi kho.
    func play(_ item: PlayItem, folder: [LibraryEntry]? = nil) {
        guard current == nil else { return }
        let model = PlayerModel(
            item: item, folder: folder, history: history, catalog: catalog,
            subtitles: SubtitleModel(catalog: catalog, translators: translators))
        model.onClose = { [weak self] in self?.current = nil }
        current = model
        model.begin()
    }
}
