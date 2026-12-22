import SwiftUI

struct LibraryView: View {
    @State private var source: LibrarySource = .pikPak

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        sourcePicker

                        if source == .pikPak {
                            continueCard
                            folderSection
                        } else {
                            ContentUnavailableView(
                                "Chưa kết nối",
                                systemImage: "externaldrive",
                                description: Text("Nguồn này sẽ được nối ở bước sau.")
                            )
                            .foregroundStyle(Palette.textMuted)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                        }
                    }
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle("Thư viện")
            .toolbarBackground(Palette.background, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    // Tìm kiếm chưa làm; để trống cho đến khi có chức năng.
                    Button {} label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .disabled(true)
                    .accessibilityLabel("Tìm kiếm")
                }
            }
        }
    }

    private var sourcePicker: some View {
        HStack(spacing: 2) {
            ForEach(LibrarySource.allCases) { item in
                Button {
                    source = item
                } label: {
                    Text(item.rawValue)
                        .font(.subheadline.weight(source == item ? .semibold : .regular))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(
                            source == item ? Palette.accentButton : Palette.surface,
                            in: RoundedRectangle(cornerRadius: 12)
                        )
                        .foregroundStyle(source == item ? Color.white : Palette.textMuted)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }

    private var continueCard: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 12)
                .fill(Palette.thumb)
                .frame(width: 116, height: 66)
                .overlay {
                    Image(systemName: "play.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(Palette.text)
                }

            VStack(alignment: .leading, spacing: 4) {
                Text("Tiếp tục xem")
                    .font(.caption)
                    .foregroundStyle(Palette.textMuted)
                Text("Phim mẫu, tập 3")
                    .font(.headline)
                    .lineLimit(1)
                Text("Còn 38 phút · có phụ đề Việt")
                    .font(.caption)
                    .foregroundStyle(Palette.textMuted)
                ProgressView(value: 0.46)
                    .tint(Palette.accent)
                    .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 20))
        .padding(.horizontal, 16)
        .padding(.top, 18)
    }

    private var folderSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Thư mục của anh")
                    .font(.headline)
                Spacer()
                Text("Mới nhất trước")
                    .font(.footnote)
                    .foregroundStyle(Palette.textMuted)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 8)

            VStack(spacing: 0) {
                let entries = LibraryEntry.samples
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    EntryRow(entry: entry)
                    if index < entries.count - 1 {
                        Divider().overlay(Palette.border)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
            .padding(.horizontal, 16)
        }
    }
}

private struct EntryRow: View {
    let entry: LibraryEntry

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: entry.kind == .folder ? "folder" : "play.rectangle")
                .font(.system(size: 22))
                .foregroundStyle(entry.kind == .folder ? Palette.accent2 : Palette.accent)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                    .font(.body)
                    .lineLimit(1)
                Text(entry.detail)
                    .font(.footnote)
                    .foregroundStyle(Palette.textMuted)
            }
            Spacer(minLength: 0)

            if entry.kind == .folder {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Palette.textMuted)
            }
        }
        .frame(height: 64)
    }
}
