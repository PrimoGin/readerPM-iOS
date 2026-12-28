import XCTest

/// Bấm thử trình duyệt của Bản 15 trên một trang bách khoa: khiên, kéo tải lại, dịch, chế độ đọc, thẻ riêng tư, mở lại thẻ.
final class BrowserTests: XCTestCase {
    private let app = XCUIApplication()

    private func shoot(_ name: String) {
        let folder = ProcessInfo.processInfo.environment["OUT"] ?? "/tmp"
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }

    private func button(_ words: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    private func tap(_ words: String, _ wait: Double = 8) {
        let it = button(words)
        XCTAssertTrue(it.waitForExistence(timeout: wait), "không thấy nút \(words)")
        if it.exists && it.isHittable { it.tap() } else { XCTFail("không bấm được \(words)") }
        sleep(1)
    }

    private func open(_ address: String) {
        app.terminate()
        app.launchArguments = ["-tab", "1", "-open", address]
        app.launch()
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 20))
        sleep(10)
    }

    func testPage() {
        continueAfterFailure = true
        open("https://en.wikipedia.org/wiki/Container_port")
        shoot("bam-w-1-trang")
        tap("chặn quảng cáo trên trang này")
        sleep(3)
        XCTAssertTrue(button("Không chặn quảng cáo trên trang này").exists, "khiên không đổi")
        shoot("bam-w-2-khien-tat")
        tap("chặn quảng cáo trên trang này")
        sleep(3)

        let page = app.webViews.firstMatch
        let top = page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
        top.press(forDuration: 0.05, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)), withVelocity: .default, thenHoldForDuration: 0.6)
        shoot("bam-w-3-keo")
        sleep(5)

        page.swipeUp()
        page.swipeUp()
        sleep(1)
        shoot("bam-w-4-thu-thanh")
        page.swipeDown()
        page.swipeDown()
        page.swipeDown()
        sleep(1)

        tap("Thêm")
        shoot("bam-w-5-menu")
        tap("Chế độ đọc")
        sleep(3)
        shoot("bam-w-6-doc")
        tap("Xong")
        tap("Thêm")
        let translate = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Dịch sang tiếng Việt'")).firstMatch
        if translate.waitForExistence(timeout: 4) { translate.tap() }
        sleep(9)
        shoot("bam-w-7-dich")
        tap("Thêm")
        tap("Thẻ riêng tư mới")
        sleep(1)
        shoot("bam-w-8-rieng-tu")
        tap("Các thẻ")
        shoot("bam-w-9-cac-the")
    }

    /// Chỉ mở trang thử của Cloudflare để xem ô kiểm tra có hiện ra không, không bấm vào ô.
    func testCheckShows() {
        open("https://demo.turnstile.workers.dev/")
        sleep(8)
        shoot("bam-w-10-o-kiem-tra")
    }
}
