import SwiftUI

/// "Xem gì hôm nay?": chồng thẻ phim chưa xem. Kéo sang phải để xem, sang trái để bỏ qua.
struct PickDeck: View {
    let source: LibrarySource
    let index: SearchIndex

    @Environment(Catalog.self) private var catalog
    @Environment(Playback.self) private var playback
    @State private var cards: [SearchIndex.Item] = []
    @State private var skipped = Set<String>()
    @State private var drag = CGSize.zero
    @AppStorage(Options.looksUp) private var looksUp = true

    private var movies: MovieLibrary { .shared }

    var body: some View {
        VStack(spacing: 20) {
            Text(index.running ? "Đang đọc kho: \(index.items.count) mục…" : "Chọn trong \(index.items.lazy.filter { $0.entry.isVideo }.count) phim của \(source.rawValue)")
                .font(.footnote)
                .foregroundStyle(Palette.textMuted)
            ZStack {
                if cards.isEmpty {
                    if index.running { ProgressView() } else {
                        Text("Không còn phim nào chưa xem.").foregroundStyle(Palette.textMuted)
                    }
                }
                ForEach(Array(cards.enumerated().reversed()), id: \.element.entry.id) { i, item in
                    card(item)
                        .scaleEffect(1 - CGFloat(i) * 0.05)
                        .offset(y: CGFloat(i) * 16)
                        .offset(i == 0 ? drag : .zero)
                        .rotationEffect(.degrees(i == 0 ? Double(drag.width) / 22 : 0))
                        .allowsHitTesting(i == 0)
                        .gesture(DragGesture().onChanged { drag = $0.translation }.onEnded { end($0.translation.width) })
                        .accessibilityHidden(i > 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 14) {
                button("Bỏ qua", "xmark", Palette.surfaceRaised) { leave(-1) }
                button("Xem phim này", "play.fill", Palette.accentButton) { leave(1) }
            }
            .disabled(cards.isEmpty)
            .opacity(cards.isEmpty ? 0.4 : 1)
        }
        .foregroundStyle(Palette.text)
        .padding(20)
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("Xem gì hôm nay?")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.background, for: .navigationBar)
        .onAppear {
            index.build(source, catalog: catalog, again: source == .local)
            fill()
        }
        .onChange(of: index.items.count) { if cards.count < 3 { fill() } }
        .onChange(of: index.running) { if cards.count < 3 { fill() } }
    }

    private func fill() {
        let shown = Set(cards.map(\.entry.id))
        while cards.count < 3 {
            // Bốc đại vài chục lần thay vì lọc cả kho mỗi lượt.
            func fits(_ item: SearchIndex.Item) -> Bool {
                let film = item.entry
                return film.isVideo && !shown.contains(film.id) && !skipped.contains(film.id) && !cards.contains { $0.entry.id == film.id }
                    && !(film.size > 0 && film.size < 30_000_000) && !MyFilms.shared.hasSeen(film.playItem)
            }
            var pick = (0..<60).lazy.compactMap { _ in index.items.randomElement() }.first(where: fits)
            // Bốc mãi không trúng: đã xem gần hết. Đọc kho xong thì lọc cả kho để khỏi sót.
            if pick == nil && !index.running { pick = index.items.filter(fits).randomElement() }
            guard let pick else { return }
            cards.append(pick)
        }
    }

    private func end(_ width: CGFloat) {
        if abs(width) > 110 { leave(width > 0 ? 1 : -1) } else { withAnimation(.spring(duration: 0.3)) { drag = .zero } }
    }

    private func leave(_ side: CGFloat) {
        guard let top = cards.first else { return }
        withAnimation(.easeIn(duration: 0.22)) { drag = CGSize(width: side * 600, height: drag.height) }
        Task {
            try? await Task.sleep(for: .milliseconds(230))
            skipped.insert(top.entry.id)
            cards.removeAll { $0.entry.id == top.entry.id }
            drag = .zero
            fill()
            if side > 0 { playback.play(top.entry.playItem) }
        }
    }

    private func card(_ item: SearchIndex.Item) -> some View {
        let film = item.entry, code = movies.showsInLists && looksUp ? MovieCode.known(film.name) : nil
        return VStack(alignment: .leading, spacing: 12) {
            ZStack {
                Palette.thumb
                if let cover = code.flatMap({ movies.covers[$0] }) { Image(uiImage: cover).resizable().scaledToFit() } else if let link = URL(string: film.thumbnail), !film.thumbnail.isEmpty {
                    AsyncImage(url: link) { $0.resizable().scaledToFit() } placeholder: { ProgressView() }
                } else { Image(systemName: "film").font(.system(size: 60)).foregroundStyle(Palette.accent2) }
            }
            .frame(maxWidth: .infinity, maxHeight: 260)
            .clipped()
            .secret(24)
            VStack(alignment: .leading, spacing: 6) {
                Text(code.flatMap { movies.known[$0]?.name } ?? film.name).font(.headline).lineLimit(4).truncationMode(.middle).secret()
                Text([film.detail, item.place].filter { !$0.isEmpty }.joined(separator: " · ")).font(.footnote).foregroundStyle(Palette.textMuted).lineLimit(2)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .frame(maxWidth: 340)
        .background(Palette.surfaceRaised)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Palette.border))
        .task(id: code) { if let code { _ = try? await movies.load(code, film: film.name) } }
    }

    private func button(_ text: String, _ icon: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(text, systemImage: icon).font(.body.weight(.semibold)).foregroundStyle(Palette.ink(on: color)).frame(maxWidth: .infinity, minHeight: 52).background(color, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
