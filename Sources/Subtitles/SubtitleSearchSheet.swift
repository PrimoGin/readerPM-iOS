import SwiftUI

/// Tìm phụ đề trên SubtitleCat cho phim đang mở. Chọn tiếng là tải về và bật luôn.
struct SubtitleSearchSheet: View {
    let model: PlayerModel

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var results: [SubtitleCat.Result]?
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
                            .modifier(FieldBox())
                        Button(action: search) {
                            Image(systemName: "magnifyingglass")
                                .frame(width: 52, height: 52)
                                .background(Palette.accentButton, in: RoundedRectangle(cornerRadius: 14))
                                .foregroundStyle(.white)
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
            text = SubtitleCat.query(for: model.item.name)
            search()
        }
        .onDisappear { work?.cancel() }
    }

    private func row(_ result: SubtitleCat.Result) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { open(result) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(result.title).multilineTextAlignment(.leading)
                    if !result.info.isEmpty {
                        Text(result.info).font(.footnote).foregroundStyle(Palette.textMuted)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .contentShape(Rectangle())
            }
            if opened == result {
                ForEach(languages) { language in
                    Button { take(language, from: result) } label: {
                        Label(language.label, systemImage: "arrow.down.circle")
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            .padding(.horizontal, 14)
                            .background(language.code == "vi" ? Palette.accentButton : Palette.surfaceRaised,
                                        in: RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(busy)
                }
                if !languages.isEmpty && !languages.contains(where: { $0.code == "vi" }) {
                    Text("Bản này chưa có tiếng Việt. Anh tải tiếng khác rồi bật “Dịch sang tiếng Việt” trong bảng Phụ đề.")
                        .font(.footnote)
                        .foregroundStyle(Palette.textMuted)
                }
            }
            Divider().overlay(Palette.border)
        }
    }

    private func search() {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return }
        opened = nil
        run { results = try await SubtitleCat.search(words) }
    }

    private func open(_ result: SubtitleCat.Result) {
        if opened == result {
            opened = nil
            return
        }
        opened = result
        languages = []
        run {
            languages = try await SubtitleCat.languages(of: result)
            if languages.isEmpty { error = "Bản này chưa có file tải sẵn, anh chọn bản khác nhé." }
        }
    }

    private func take(_ language: SubtitleCat.Language, from result: SubtitleCat.Result) {
        let item = model.item
        run {
            let data = try await SubtitleCat.download(language)
            guard model.item == item else { return } // đã sang tập khác
            try model.subtitles.add(data, name: language.label + " · " + result.title, for: item)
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
