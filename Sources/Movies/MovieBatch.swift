import Observation

/// "Lấy thông tin cả thư mục": đi hết thư mục và các thư mục con, tra từng mã phim một lượt. Rời app thì dừng lại chờ.
@MainActor
@Observable
final class MovieBatch {
    static let shared = MovieBatch()

    private(set) var isRunning = false
    private(set) var done = 0
    private(set) var total = 0
    private(set) var found = 0
    private(set) var folders = 0
    /// Câu tổng kết sau khi xong, anh bấm đóng thì mất.
    var note: String?
    @ObservationIgnored private var work: Task<Void, Never>?
    private static let most = 1000

    func start(_ folder: Folder, _ catalog: Catalog) {
        guard !isRunning else { return }
        (isRunning, done, total, found, folders, note) = (true, 0, 0, 0, 0, nil)
        MovieLibrary.shared.showsInLists = true
        work = Task {
            defer { isRunning = false }
            var queue = [folder], films: [(code: String, name: String)] = [], had = Set<String>()
            while !queue.isEmpty, folders < Self.most, !Task.isCancelled {
                let next = queue.removeFirst()
                folders += 1
                do {
                    for entry in try await catalog.list(next) {
                        if let inside = entry.folder { queue.append(inside) } else if entry.isVideo, let code = MovieCode.known(entry.name), had.insert(code).inserted {
                            films.append((code, entry.name))
                        }
                    }
                } catch where error is PikPakError {
                    return note = "Dừng vì PikPak báo: " + (errorText(error) ?? "bị ngắt")
                } catch {}
                total = films.count
            }
            /// Số phim liền nhau tra bị lỗi: nghỉ dài dần, sáu phim liền thì thôi, khỏi hỏi dồn trang đang chặn.
            var troubles = 0
            for film in films {
                guard !Task.isCancelled else { break }
                do {
                    if try await MovieLibrary.shared.load(film.code, film: film.name) != nil { found += 1 }
                    troubles = 0
                } catch {
                    guard !Task.isCancelled else { break }
                    troubles += 1
                    if troubles >= 6 {
                        return note = "Dừng ở phim \(done)/\(total), có thông tin \(found) phim. " + (errorText(error) ?? "Trang tra cứu không trả lời.") + " Bấm lại sau thì app tra tiếp phim còn thiếu."
                    }
                    try? await Task.sleep(for: .seconds(3 * troubles))
                }
                done += 1
            }
            note = Task.isCancelled ? "Đã dừng, có thông tin \(found)/\(done) phim." : total == 0 ? "Không thấy mã phim nào trong thư mục này." : "Xong, có thông tin \(found)/\(total) phim."
        }
    }

    func stop() { work?.cancel() }
}
