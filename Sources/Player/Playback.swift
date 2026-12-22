import Foundation
import Observation

/// Mở và đóng trình phát từ bất cứ màn nào.
@MainActor
@Observable
final class Playback {
    private(set) var current: PlayerModel?
    let history = WatchHistory()

    @ObservationIgnored private let pikpak: PikPakModel

    init(pikpak: PikPakModel) { self.pikpak = pikpak }

    /// `siblings`: các phim cùng thư mục, để có "Tập kế"; bỏ trống thì trình phát tự hỏi kho.
    func play(_ item: PlayItem, siblings: [PlayItem]? = nil) {
        guard current == nil else { return }
        let pikpak = pikpak
        let model = PlayerModel(
            item: item,
            siblings: siblings,
            history: history,
            source: PlaySource(
                links: { item in
                    let file = try await pikpak.file(id: item.fileId)
                    var urls: [URL] = []
                    for link in [file.originalLink, file.mediaLink] {
                        if let url = URL(string: link), !link.isEmpty, !urls.contains(url) { urls.append(url) }
                    }
                    if urls.isEmpty { throw PikPakError.message("PikPak không trả link cho phim này.") }
                    return urls
                },
                siblings: { item in
                    try await pikpak.list(folder: item.folderId).filter(\.isVideo).map { PlayItem($0) }
                }
            )
        )
        model.onClose = { [weak self] in self?.current = nil }
        current = model
        model.begin()
    }
}
