import SwiftUI

/// Một ô trong thư mục: một mục, hoặc nhiều bản của cùng một mã phim.
struct FilmGroup: Identifiable {
    var versions: [LibraryEntry]
    let code: String?

    var main: LibraryEntry { versions[0] }
    var id: String { main.id }

    /// Giữ thứ tự đang xếp; các bản cùng mã dồn về chỗ của bản đầu tiên, bản nặng nhất đứng trước.
    @MainActor
    static func make(_ files: [LibraryEntry], groups: Bool) -> [FilmGroup] {
        var out: [FilmGroup] = [], places: [String: Int] = [:]
        for file in files {
            let code = file.isVideo ? MovieCode.known(file.name) : nil
            if groups, let code, let i = places[code] {
                out[i].versions.append(file)
                continue
            }
            if let code { places[code] = out.count }
            out.append(FilmGroup(versions: [file], code: code))
        }
        for i in out.indices where out[i].versions.count > 1 { out[i].versions.sort { $0.size > $1.size } }
        return out
    }
}

extension MovieCode {
    @MainActor private static var had: [String: String?] = [:]

    /// Như `find`, nhớ kết quả: danh sách vẽ lại liên tục mà dò mã thì chậm.
    @MainActor static func known(_ name: String) -> String? {
        if let code = had[name] { return code }
        if had.count > 20_000 { had = [:] }
        let code = find(name)
        had[name] = .some(code)
        return code
    }
}

/// Ô phim trong lưới: ảnh bìa theo mã, hoặc ảnh xem trước của PikPak.
struct FilmCard: View {
    let group: FilmGroup
    let progress: Double?

    @AppStorage(Options.looksUp) private var looksUp = true
    private var movies: MovieLibrary { .shared }

    var body: some View {
        let file = group.main, code = movies.showsInLists && looksUp ? group.code : nil
        VStack(alignment: .leading, spacing: 6) {
            Color.clear
                .aspectRatio(1.45, contentMode: .fit)
                .overlay { picture(code.flatMap { movies.covers[$0] }) }
                .background(Palette.thumb.opacity(0.5))
                .secret(14)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(alignment: .topTrailing) {
                    HStack(spacing: 4) {
                        if group.versions.count > 1 { tag("\(group.versions.count) bản") }
                        if MyFilms.shared.hasSeen(file.playItem) { tag("Đã xem") }
                    }
                    .padding(6)
                }
                .overlay(alignment: .bottom) { if let progress { ProgressView(value: progress).tint(Palette.accent).padding(6) } }
            Text(code.flatMap { movies.known[$0]?.name } ?? file.name)
                .font(.footnote)
                .lineLimit(2)
                .truncationMode(.middle)
                .multilineTextAlignment(.leading)
                .secret()
            Text((group.code.map { $0 + " · " } ?? "") + file.detail).font(.caption2).foregroundStyle(Palette.textMuted).lineLimit(1)
        }
        .foregroundStyle(Palette.text)
        .frame(maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .task(id: code) { if let code { _ = try? await movies.load(code, film: file.name) } }
    }

    @ViewBuilder private func picture(_ cover: UIImage?) -> some View {
        if let cover { Image(uiImage: cover).resizable().scaledToFill() } else if let link = URL(string: group.main.thumbnail), !group.main.thumbnail.isEmpty {
            AsyncImage(url: link) { $0.resizable().scaledToFill() } placeholder: { icon }
        } else { icon }
    }

    private var icon: some View { Image(systemName: "play.rectangle").font(.system(size: 30)).foregroundStyle(Palette.accent2) }

    private func tag(_ text: String) -> some View {
        Text(text).font(.caption2.weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 3).background(.black.opacity(0.65), in: Capsule())
    }
}
