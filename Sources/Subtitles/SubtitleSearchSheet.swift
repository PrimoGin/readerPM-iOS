import SwiftUI

/// Tìm phụ đề trên SubtitleCat cho phim đang mở. Chọn tiếng là tải về và bật luôn.
struct SubtitleSearchSheet: View {
    let model: PlayerModel

    @Environment(\.dismiss) private var dismiss
    @Environment(Translators.self) private var translators
    @State private var text = ""
    @State private var results: [SubtitleCat.Result]?
    /// Vừa tìm theo mã phim Nhật: bản từ tiếng Nhật đứng đầu.
    @State private var isJapanese = false
    @State private var opened: SubtitleCat.Result?
    @State private var languages: [SubtitleCat.Language] = []
    @State private var busy = false
    @State private var error: String?
    @State private var work: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        TextField("", text: $text, prompt: Text("Tên phim hoặc mã phim").foregroundStyle(Palette.textMuted))
                            .submitLabel(.search)
                            .onSubmit(search)
                            .clearable($text)
                            .modifier(FieldBox())
                        Button(action: search) {
                            Image(systemName: "magnifyingglass")
                                .frame(width: 52, height: 52)
                                .accentPlate(in: RoundedRectangle(cornerRadius: 14))
                        }
                        .accessibilityLabel("Tìm")
                    }
                    if busy { ProgressView().frame(maxWidth: .infinity).padding(.top, 8) }
                    if let error { Text(error).font(.subheadline).foregroundStyle(Palette.tabActive) }
                    if let results {
                        if results.isEmpty && !busy {
                            Text("SubtitleCat chưa có phụ đề nào cho tên này. Anh thử rút ngắn tên lại.")
                                .foregroundStyle(Palette.textMuted)
                        }
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(results) { result in row(result) }
                        }
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.text)
                .padding(20)
            }
            .scrollDismissesKeyboard(.immediately)
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("Tìm trên SubtitleCat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Đóng") { dismiss() } } }
        }
        .tint(Palette.tabActive)
        .onAppear {
            guard text.isEmpty else { return }
            // Có mã phim thì chỉ tìm bằng mã, như bản Android: chữ phía sau làm trang không ra kết quả.
            text = SubtitleCat.words(for: model.item.name)
            search()
        }
        .onDisappear { work?.cancel() }
    }

    private func row(_ result: SubtitleCat.Result) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { open(result) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    if isJapanese, result.id == results?.first?.id, result.place < 2 {
                        Text("Nên chọn để dịch").font(.footnote.weight(.semibold)).foregroundStyle(Palette.accent2)
                    }
                    Text(result.title).multilineTextAlignment(.leading)
                    if result.languages != nil {
                        Text(result.hasVietnamese ? "Có tiếng Việt" : "Chưa có tiếng Việt")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(result.hasVietnamese ? Palette.tabActive : Palette.textMuted)
                    }
                    if !result.info.isEmpty {
                        Text(result.info).font(.footnote).foregroundStyle(Palette.textMuted)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .contentShape(Rectangle())
            }
            if opened?.id == result.id {
                if let source = SubtitleCat.Result(result, languages).source {
                    Button { take(source, from: result, translates: true) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("Dịch bằng \(translators.preferred.rawValue) khi xem", systemImage: "character.bubble")
                            Text("Từ bản \(source.label.lowercased()), hiện cả tiếng gốc, dùng bảng tên riêng").font(.footnote).foregroundStyle(Palette.textMuted)
                        }
                        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                        .padding(.horizontal, 14)
                        .background(Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(busy)
                }
                ForEach(languages) { language in
                    Button { take(language, from: result) } label: {
                        Label(language.label, systemImage: "arrow.down.circle")
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            .padding(.horizontal, 14)
                            .foregroundStyle(language.code == "vi" ? Palette.onAccent : Palette.text)
                            .background(language.code == "vi" ? Palette.accentButton : Palette.surfaceRaised,
                                        in: RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(busy)
                }
                if !languages.isEmpty && !languages.contains(where: { $0.code == "vi" }) {
                    Text("Bản này chưa có tiếng Việt.").font(.footnote).foregroundStyle(Palette.textMuted)
                }
            }
            Divider().overlay(Palette.border)
        }
    }

    private func search() {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return }
        opened = nil
        run {
            let japanese = MovieCode.find(words) != nil
            var found = try await SubtitleCat.search(words)
            if japanese { found = SubtitleCat.fromJapaneseFirst(found) }
            isJapanese = japanese
            results = found
            // Danh sách hiện ngay, xem xong bản nào có tiếng Việt thì ghi thêm.
            let sorted = await SubtitleCat.withLanguages(found, japanese: japanese)
            if !Task.isCancelled && opened == nil { results = sorted }
        }
    }

    private func open(_ result: SubtitleCat.Result) {
        if opened?.id == result.id {
            opened = nil
            return
        }
        opened = result
        languages = result.languages ?? []
        guard result.languages == nil else {
            error = languages.isEmpty ? "Bản này chưa có file tải sẵn, anh chọn bản khác nhé." : nil
            return
        }
        run {
            languages = try await SubtitleCat.languages(of: result)
            if languages.isEmpty { error = "Bản này chưa có file tải sẵn, anh chọn bản khác nhé." }
        }
    }

    private func take(_ language: SubtitleCat.Language, from result: SubtitleCat.Result, translates: Bool = false) {
        let item = model.item
        run {
            let data = try await SubtitleCat.download(language)
            guard model.item == item else { return } // đã sang tập khác
            // Tên file như bản Android; số của trang để hai bản cùng phim không đè nhau.
            let film = MovieCode.find(item.name) ?? MovieCode.find(result.title) ?? String(result.title.prefix(40)).replacingOccurrences(of: " · ", with: " ")
            try model.subtitles.add(data, name: "\(film) · SubtitleCat \(result.number) · \(language.label)", for: item, asMain: translates)
            if translates { model.subtitles.translates = true }
            dismiss()
        }
    }

    private func run(_ job: @escaping @MainActor () async throws -> Void) {
        work?.cancel()
        busy = true
        error = nil
        work = Task {
            do { try await job() } catch {
                if !Task.isCancelled { self.error = errorText(error) }
            }
            if !Task.isCancelled { busy = false }
        }
    }
}
