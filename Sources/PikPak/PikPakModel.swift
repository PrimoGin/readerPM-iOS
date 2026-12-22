import Foundation
import Observation

struct CaptchaRequest: Identifiable {
    let id = UUID()
    let url: URL
}

/// Trạng thái PikPak cho giao diện: đăng nhập chưa, trang xác minh đang chờ, và cổng gọi API.
@MainActor
@Observable
final class PikPakModel {
    private(set) var isLoggedIn: Bool
    private(set) var username: String
    private(set) var remembersPassword: Bool
    /// Lời nhắn trên màn đăng nhập (hết phiên...).
    var notice: String?
    private(set) var storageWarning: String?
    private(set) var captcha: CaptchaRequest?
    /// Một tấm khác đang mở và tự lo hiện trang xác minh.
    var captchaInSheet = false

    @ObservationIgnored private let api: PikPakAPI
    @ObservationIgnored private var captchaWaiters: [CheckedContinuation<String?, Never>] = []
    @ObservationIgnored private var lastCaptchaEnd = Date.distantPast

    init() {
        let session = PikPakSession.load()
        api = PikPakAPI(session: session)
        isLoggedIn = session.isLoggedIn
        username = session.username
        remembersPassword = PikPakSession.savedPassword != nil
    }

    func login(username: String, password: String, remember: Bool) async throws {
        try await run { try await $0.login(username: username, password: password, remember: remember) }
        self.username = username
        remembersPassword = remember
        storageWarning = await api.storageError
        notice = nil
        isLoggedIn = true
    }

    func logout() async {
        await api.logout()
        username = ""
        remembersPassword = false
        storageWarning = nil
        notice = nil
        isLoggedIn = false
    }

    func forgetPassword() async {
        await api.forgetPassword()
        remembersPassword = false
    }

    func list(folder: String) async throws -> [PikPakFile] {
        try await run { try await $0.list(folder: folder) }
    }

    func file(id: String) async throws -> PikPakFile {
        try await run { try await $0.file(id: id) }
    }

    func addOffline(_ link: String) async throws {
        try await run { try await $0.addOffline(link) }
    }

    func quota() async throws -> (total: Int64, used: Int64) {
        try await run { try await $0.quota() }
    }

    func offlineTasks() async throws -> [PikPakTask] {
        try await run { try await $0.offlineTasks() }
    }

    func open(_ share: PikPakShare) async throws -> PikPakShareContent {
        try await run { try await $0.open(share) }
    }

    func save(_ share: PikPakShare, token: String, fileIds: [String]) async throws {
        try await run { try await $0.save(share, token: token, fileIds: fileIds) }
    }

    /// Gọi API; PikPak đòi xác minh thì mở trang rồi gọi lại một lần.
    private func run<T: Sendable>(_ work: @Sendable (PikPakAPI) async throws -> T) async throws -> T {
        do {
            do {
                return try await work(api)
            } catch let PikPakError.needCaptcha(url, signIn) {
                guard let token = await askCaptcha(url) else {
                    throw PikPakError.message("Chưa hoàn tất xác minh.")
                }
                await api.acceptCaptcha(token, signIn: signIn)
                return try await work(api)
            }
        } catch let PikPakError.sessionExpired(text) {
            notice = text
            isLoggedIn = false
            throw PikPakError.sessionExpired(text)
        }
    }

    private func askCaptcha(_ url: URL) async -> String? {
        // Tấm trước đang trượt xuống mà mở tấm mới ngay thì SwiftUI có thể bỏ qua.
        if Date().timeIntervalSince(lastCaptchaEnd) < 0.8 { try? await Task.sleep(for: .seconds(0.8)) }
        return await withCheckedContinuation { waiter in
            captchaWaiters.append(waiter)
            if captcha == nil { captcha = CaptchaRequest(url: url) }
        }
    }

    /// `nil`: anh bấm Huỷ.
    func finishCaptcha(_ token: String?) {
        captcha = nil
        lastCaptchaEnd = Date()
        let waiters = captchaWaiters
        captchaWaiters = []
        for waiter in waiters { waiter.resume(returning: token) }
    }
}

/// Câu báo lỗi cho người xem; `nil` khi chỉ là yêu cầu bị huỷ.
func errorText(_ error: Error) -> String? {
    if error is CancellationError { return nil }
    if let e = error as? URLError {
        switch e.code {
        case .cancelled: return nil
        case .timedOut: return "Hết thời gian chờ, anh thử lại nhé."
        case .notConnectedToInternet, .cannotFindHost, .cannotConnectToHost, .networkConnectionLost, .dnsLookupFailed:
            return "Không có mạng hoặc máy chủ không trả lời."
        default: break
        }
    }
    return error.localizedDescription
}
