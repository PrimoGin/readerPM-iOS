import Foundation

/// Nguồn phim trên màn Thư viện.
enum LibrarySource: String, CaseIterable, Identifiable {
    case pikPak = "PikPak"
    case nas = "NAS"
    case telegram = "Telegram"
    case local = "Trên máy"

    var id: String { rawValue }
}

/// Một dòng trong danh sách thư mục. Hiện chỉ dùng dữ liệu mẫu;
/// giai đoạn 1 bước 2 sẽ thay bằng dữ liệu thật từ PikPak.
struct LibraryEntry: Identifiable, Hashable {
    enum Kind: Hashable {
        case folder
        case video
    }

    let id: String
    let kind: Kind
    let name: String
    let detail: String

    static let samples: [LibraryEntry] = [
        LibraryEntry(id: "f-phim-bo", kind: .folder, name: "Phim bộ", detail: "Thư mục · 24 mục"),
        LibraryEntry(id: "f-phim-le", kind: .folder, name: "Phim lẻ", detail: "Thư mục · 12 mục"),
        LibraryEntry(id: "v-tai-lieu", kind: .video, name: "Phim tài liệu mẫu.mkv", detail: "2,1 GB · 1 giờ 42 phút"),
        LibraryEntry(id: "v-chuyen-di", kind: .video, name: "Video chuyến đi.mp4", detail: "640 MB · 12 phút"),
        LibraryEntry(id: "v-hoa-nhac", kind: .video, name: "Buổi hoà nhạc mẫu.mp4", detail: "1,4 GB · 58 phút"),
        LibraryEntry(id: "v-phong-van", kind: .video, name: "Phỏng vấn mẫu.mkv", detail: "820 MB · 31 phút"),
    ]
}
