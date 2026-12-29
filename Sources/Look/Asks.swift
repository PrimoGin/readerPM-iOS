import SwiftUI

/// Hỏi trước khi làm. Từ iOS 26, `confirmationDialog` thành bong bóng bám vào mép danh sách, xa chỗ vừa bấm và không có nút Huỷ,
/// nên máy đó dùng hộp thoại đứng giữa màn; máy cũ vẫn là bảng trượt từ dưới lên.
extension View {
    func asks(_ title: String, isPresented: Binding<Bool>, titleVisibility: Visibility = .visible, @ViewBuilder actions: () -> some View) -> some View {
        asks(title, isPresented: isPresented, titleVisibility: titleVisibility, actions: actions) { EmptyView() }
    }

    @ViewBuilder func asks(_ title: String, isPresented: Binding<Bool>, titleVisibility: Visibility = .visible,
                           @ViewBuilder actions: () -> some View, @ViewBuilder message: () -> some View) -> some View {
        if Liquid.isReal { alert(title, isPresented: isPresented, actions: actions, message: message) } else {
            confirmationDialog(title, isPresented: isPresented, titleVisibility: titleVisibility, actions: actions, message: message)
        }
    }

    func asks<T>(_ title: String, isPresented: Binding<Bool>, titleVisibility: Visibility = .visible, presenting: T?,
                 @ViewBuilder actions: (T) -> some View) -> some View {
        asks(title, isPresented: isPresented, titleVisibility: titleVisibility, presenting: presenting, actions: actions) { _ in EmptyView() }
    }

    @ViewBuilder func asks<T>(_ title: String, isPresented: Binding<Bool>, titleVisibility: Visibility = .visible, presenting: T?,
                              @ViewBuilder actions: (T) -> some View, @ViewBuilder message: (T) -> some View) -> some View {
        if Liquid.isReal { alert(title, isPresented: isPresented, presenting: presenting, actions: actions, message: message) } else {
            confirmationDialog(title, isPresented: isPresented, titleVisibility: titleVisibility, presenting: presenting, actions: actions, message: message)
        }
    }
}
