import SwiftUI

/// Khung chung của các trang Cài đặt: cuộn dọc, nền tối, chia nhóm.
struct SettingsPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(Palette.text)
                .padding(16)
        }
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.background, for: .navigationBar)
    }
}

/// Một nhóm mục có tên, và lời giải thích ở dưới nếu cần.
struct SettingsGroup<Content: View>: View {
    var title: String?
    var note: String?
    @ViewBuilder let content: () -> Content

    init(_ title: String? = nil, note: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.note = note
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.textMuted).padding(.horizontal, 4)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 0, content: content)
                .padding(.horizontal, 16)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
            if let note { Text(note).font(.footnote).foregroundStyle(Palette.textMuted).padding(.horizontal, 4) }
        }
    }
}

struct SettingsLine: View {
    var body: some View { Divider().overlay(Palette.border).padding(.leading, 42) }
}

/// Icon, tên mục, và một câu ghi đang chọn gì hoặc để làm gì.
struct SettingLabel: View {
    let icon: String
    let title: String
    var note: String?
    var color = Palette.text

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 19)).foregroundStyle(Palette.accent2).frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).foregroundStyle(color)
                if let note, !note.isEmpty { Text(note).font(.footnote).foregroundStyle(Palette.textMuted) }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Mục mở ra trang khác.
struct SettingLink<Screen: View>: View {
    let icon: String
    let title: String
    var note: String?
    @ViewBuilder let screen: () -> Screen

    var body: some View {
        NavigationLink(destination: screen) {
            HStack(spacing: 10) {
                SettingLabel(icon: icon, title: title, note: note)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.textMuted).accessibilityHidden(true)
            }
        }
        .buttonStyle(.plain)
    }
}

struct SettingToggle: View {
    let icon: String
    let title: String
    var note: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) { SettingLabel(icon: icon, title: title, note: note) }.toggleStyle(LucianSwitch())
    }
}

/// Mục bấm vào là làm ngay.
struct SettingButton: View {
    let icon: String
    let title: String
    var note: String?
    var color = Palette.text
    var isBusy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                SettingLabel(icon: icon, title: title, note: note, color: color)
                if isBusy { ProgressView() }
            }
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
    }
}

/// Mục chọn một trong nhiều cách; bấm vào mở trang liệt kê, mỗi cách có lời giải thích.
struct SettingChoice<Value: Hashable>: View {
    struct Option: Identifiable {
        let value: Value
        let name: String
        var note: String?
        var id: Value { value }
    }

    let icon: String
    let title: String
    /// Câu hiện dưới tên mục; để trống thì hiện tên cách đang chọn.
    var note: String?
    var explanation: String?
    let options: [Option]
    @Binding var choice: Value

    var body: some View {
        SettingLink(icon: icon, title: title, note: note ?? options.first { $0.value == choice }?.name) {
            ChoiceScreen(title: title, explanation: explanation, options: options, choice: $choice)
        }
    }

    private struct ChoiceScreen: View {
        let title: String
        let explanation: String?
        let options: [Option]
        @Binding var choice: Value
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            SettingsPage(title: title) {
                SettingsGroup(note: explanation) {
                    ForEach(options) { option in
                        Button {
                            Motion.tick()
                            choice = option.value
                            Task {
                                // Để thấy dấu tích vẽ xong rồi mới quay ra.
                                try? await Task.sleep(for: .milliseconds(380))
                                dismiss()
                            }
                        } label: {
                            HStack(spacing: 14) {
                                CheckDot(isOn: option.value == choice)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(option.name)
                                    if let note = option.note, !note.isEmpty { Text(note).font(.footnote).foregroundStyle(Palette.textMuted) }
                                }
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.vertical, 11)
                            .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(option.value == choice ? .isSelected : [])
                        if option.id != options.last?.id { SettingsLine() }
                    }
                }
            }
        }
    }
}
