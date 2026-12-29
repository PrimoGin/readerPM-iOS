import SwiftUI

extension View {
    /// Lucian UX/UI Prompt #061 · MIT License (c) 2026 Seokwoooo · https://lucianlabs.dev/uxui-prompt/#061
    /// Ảnh lớn lên từ đúng dòng vừa bấm, vuốt xuống thì thu về chỗ cũ. Từ iOS 18 máy có sẵn kiểu này; iOS 17 thì mở như thường.
    @ViewBuilder func grows(from id: String, in space: Namespace.ID) -> some View {
        if #available(iOS 18, *) { navigationTransition(.zoom(sourceID: id, in: space)) } else { self }
    }

    @ViewBuilder func growSource(_ id: String, in space: Namespace.ID) -> some View {
        if #available(iOS 18, *) { matchedTransitionSource(id: id, in: space) } else { self }
    }
}
