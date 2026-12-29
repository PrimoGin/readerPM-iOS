import SwiftUI

/// Hỏi trước khi làm. Từ iOS 26, `confirmationDialog` thành bong bóng bám vào mép danh sách, xa chỗ vừa bấm và không có nút Huỷ,
/// nên máy đó dùng hộp thoại đứng giữa màn; máy cũ vẫn là bảng trượt từ dưới lên.
extension View {
    func asksFirst<A: View>(_ title: String, isPresented: Binding<Bool>, titleVisibility: Visibility, @ViewBuilder actions: () -> A) -> some View {
        modifier(Asker(title: title, isPresented: isPresented, titleVisibility: titleVisibility, actions: actions(), message: EmptyView()))
    }

    func asksFirst<A: View, M: View>(_ title: String, isPresented: Binding<Bool>, titleVisibility: Visibility, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View {
        modifier(Asker(title: title, isPresented: isPresented, titleVisibility: titleVisibility, actions: actions(), message: message()))
    }

    func asksFirst<T, A: View>(_ title: String, isPresented: Binding<Bool>, titleVisibility: Visibility, presenting: T?, @ViewBuilder actions: @escaping (T) -> A) -> some View {
        modifier(AskerAbout(title: title, isPresented: isPresented, titleVisibility: titleVisibility, about: presenting, actions: actions, message: { _ in EmptyView() }))
    }

    func asksFirst<T, A: View, M: View>(_ title: String, isPresented: Binding<Bool>, titleVisibility: Visibility, presenting: T?,
                                   @ViewBuilder actions: @escaping (T) -> A, @ViewBuilder message: @escaping (T) -> M) -> some View {
        modifier(AskerAbout(title: title, isPresented: isPresented, titleVisibility: titleVisibility, about: presenting, actions: actions, message: message))
    }
}

private struct Asker<A: View, M: View>: ViewModifier {
    let title: String
    let isPresented: Binding<Bool>
    let titleVisibility: Visibility
    let actions: A
    let message: M

    func body(content: Content) -> some View {
        if Liquid.isReal {
            content.alert(title, isPresented: isPresented) { actions } message: { message }
        } else {
            content.confirmationDialog(title, isPresented: isPresented, titleVisibility: titleVisibility) { actions } message: { message }
        }
    }
}

private struct AskerAbout<T, A: View, M: View>: ViewModifier {
    let title: String
    let isPresented: Binding<Bool>
    let titleVisibility: Visibility
    let about: T?
    let actions: (T) -> A
    let message: (T) -> M

    func body(content: Content) -> some View {
        if Liquid.isReal {
            content.alert(title, isPresented: isPresented, presenting: about, actions: actions, message: message)
        } else {
            content.confirmationDialog(title, isPresented: isPresented, titleVisibility: titleVisibility, presenting: about, actions: actions, message: message)
        }
    }
}
