import Foundation
import Observation

/// Mở và đóng trình phát từ bất cứ màn nào.
@MainActor
@Observable
final class Playback {
    private(set) var current: PlayerModel?
    let history = WatchHistory()

    @ObservationIgnored private let catalog: Catalog

    init(catalog: Catalog) { self.catalog = catalog }

    /// `siblings`: các phim cùng thư mục, để có "Tập kế"; bỏ trống thì trình phát tự hỏi kho.
    func play(_ item: PlayItem, siblings: [PlayItem]? = nil) {
        guard current == nil else { return }
        let model = PlayerModel(item: item, siblings: siblings, history: history, catalog: catalog)
        model.onClose = { [weak self] in self?.current = nil }
        current = model
        model.begin()
    }
}
