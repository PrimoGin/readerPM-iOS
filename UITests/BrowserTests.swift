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
        // Trên iOS 26 menu dài thì cuộn được, mục này nằm dưới.
        for _ in 0..<3 where !button("Thẻ riêng tư mới").isHittable {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.6)).press(forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.2)))
            sleep(1)
        }
        tap("Thẻ riêng tư mới")
        sleep(1)
        shoot("bam-w-8-rieng-tu")
        tap("Các thẻ")
        shoot("bam-w-9-cac-the")
    }

    /// Hai dấu x như Safari: trong ô thì xoá chữ mà bàn phím vẫn mở, ngoài ô thì thôi nhập và giữ nguyên trang.
    func testAddress() {
        continueAfterFailure = true
        open("https://en.wikipedia.org/wiki/Container_port")
        let field = app.textFields["Địa chỉ trang"]
        XCTAssertFalse(button("Xoá chữ").exists, "chưa gõ mà đã hiện dấu x")
        // Khung của ô trùm cả khiên lẫn ngôi sao: chạm vào khoảng giữa như ngón tay.
        let left = button("chặn quảng cáo trên trang này").frame, right = button("Ghim trang").frame
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: (left.maxX + right.minX) / 2, dy: left.midY)).tap()
        sleep(2)
        shoot("bam-d-1-cham")
        tap("Xoá chữ")
        XCTAssertFalse((field.value as? String ?? "").contains("wikipedia"), "chưa xoá hết chữ")
        XCTAssertFalse(button("Xoá chữ").exists, "ô trống mà vẫn còn dấu x")
        shoot("bam-d-2-xoa")
        app.typeText("cang bien") // bàn phím đã đóng thì dòng này báo lỗi
        sleep(2)
        shoot("bam-d-3-go")
        // Mũi tên ↖: đưa gợi ý lên ô, chưa tìm, bàn phím vẫn mở.
        let arrow = button("lên thanh địa chỉ")
        XCTAssertTrue(arrow.waitForExistence(timeout: 8), "gợi ý không có mũi tên")
        if arrow.exists {
            arrow.tap()
            sleep(2)
            XCTAssertNotEqual(field.value as? String, "cang bien", "bấm mũi tên mà chữ không lên ô")
            XCTAssertTrue(button("Thôi nhập địa chỉ").exists, "bấm mũi tên mà thoát ra")
            shoot("bam-d-3b-mui-ten")
        }
        tap("Xoá chữ")
        tap("Thôi nhập địa chỉ")
        XCTAssertTrue(button("Ghim trang").waitForExistence(timeout: 4), "chưa về thanh thường")
        XCTAssertFalse(button("Thôi nhập địa chỉ").exists)
        shoot("bam-d-4-thoi")
        // Chạm bằng toạ độ như ngón tay: `field.tap()` lần hai có lúc trúng cái khiên.
        let shield = button("chặn quảng cáo trên trang này")
        print("BAM-TEP ô \(field.frame) khiên \(shield.frame) sao \(button("Ghim trang").frame)")
        let from = shield.frame.maxX, to = button("Ghim trang").frame.minX
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: (from + to) / 2, dy: shield.frame.midY)).tap()
        sleep(2)
        shoot("bam-d-5-boi-den")
        app.typeText("tau")
        sleep(1)
        XCTAssertEqual(field.value as? String, "tau", "chưa bôi hết dòng khi chạm vào")
        tap("Thôi nhập địa chỉ")
        // Chạm sát cái khiên và sát ngôi sao cũng phải vào ô, không trúng nút bên cạnh.
        for x in [from + 6, to - 6] {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: shield.frame.midY)).tap()
            sleep(1)
            XCTAssertTrue(button("Thôi nhập địa chỉ").exists, "chạm ở \(x) mà không vào ô")
            if button("Thôi nhập địa chỉ").exists { tap("Thôi nhập địa chỉ") }
        }
    }

    /// Chỉ mở trang thử của Cloudflare để xem ô kiểm tra có hiện ra không, không bấm vào ô.
    func testCheckShows() {
        open("https://demo.turnstile.workers.dev/")
        sleep(8)
        shoot("bam-w-10-o-kiem-tra")
    }
}
