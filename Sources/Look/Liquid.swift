import SwiftUI

/// Kính thật của iOS 26 trở lên (Liquid Glass). Cần dựng bằng Xcode 26; dựng bằng bản cũ hoặc máy iOS 17, 18 thì dùng kính mờ tự vẽ.
enum Liquid {
    static var isReal: Bool {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { return true }
        #endif
        return false
    }
}

extension View {
    /// `touch`: kính lún và sáng lên theo ngón tay, cho nút bấm. `tint`: pha màu, cho bảng nhiều chữ.
    @ViewBuilder func liquid<S: InsettableShape>(_ shape: S, touch: Bool = false, tint: Color? = nil) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            glassEffect(Glass.regular.tint(tint).interactive(touch), in: shape)
        } else { frosted(shape) }
        #else
        frosted(shape)
        #endif
    }

    private func frosted<S: InsettableShape>(_ shape: S) -> some View {
        background {
            shape.fill(.ultraThinMaterial)
                .overlay(shape.fill(Palette.tabBar.opacity(0.5)))
                .overlay(shape.strokeBorder(Palette.text.opacity(0.14)))
        }
    }
}

/// Gom nhiều miếng kính nằm gần nhau cho máy vẽ một lượt, đỡ nặng.
struct GlassGroup<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { GlassEffectContainer(spacing: 0, content: content) } else { content() }
        #else
        content()
        #endif
    }
}
