import XCTest

/// Bấm thử màn chat Telegram với chat mẫu. Chỉ chạy khi `thu.yml` có `bam: true`; ảnh ghi ra thư mục OUT của máy chạy.
final class ChatTests: XCTestCase {
    private let app = XCUIApplication()

    private func shoot(_ name: String) {
        let folder = ProcessInfo.processInfo.environment["OUT"] ?? "/tmp"
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }

    override func setUp() {
        continueAfterFailure = true
        app.launchArguments = ["--screen", "chat"]
        app.launch()
    }

    func testChat() {
        let last = app.staticTexts["Tối nay xem tập 3 nhé anh em"]
        XCTAssertTrue(last.waitForExistence(timeout: 20))
        shoot("bam-1-mo")

        // Giữ một tin: bảng việc hiện đúng chiều.
        last.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Trả lời"].waitForExistence(timeout: 6))
        sleep(1)
        shoot("bam-2-giu")
        app.buttons["Trả lời"].tap()
        sleep(1)

        // Gõ chữ khi đang trả lời: bàn phím không che ô nhắn.
        app.typeText("Ok, 9 gio nhe")
        sleep(1)
        shoot("bam-3-go")

        // Kéo lên đọc tin cũ, rồi về tin mới nhất.
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        sleep(1)
        shoot("bam-4-tin-cu")
        let thanks = app.staticTexts["Cảm ơn em, để anh xem"]
        XCTAssertFalse(thanks.exists && thanks.isHittable)
        let down = app.buttons["Tới tin mới nhất"]
        XCTAssertTrue(down.waitForExistence(timeout: 4))
        down.tap()
        sleep(2)
        shoot("bam-5-ve-cuoi")
        XCTAssertTrue(thanks.exists && thanks.isHittable)

        // Bấm đoạn trả lời: nhảy tới tin cũ, tô viền.
        app.buttons["Tới tin được trả lời"].firstMatch.tap()
        usleep(1_200_000)
        shoot("bam-6-nhay")
        let old = app.staticTexts["Tin cũ số 20"]
        XCTAssertTrue(old.exists && old.isHittable)
        if down.waitForExistence(timeout: 3) { down.tap() }
        sleep(2)

        // Bấm link PikPak trong tin.
        let link = app.links.firstMatch
        if link.waitForExistence(timeout: 4) { link.tap() } else {
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'mypikpak'")).firstMatch.tap()
        }
        sleep(2)
        shoot("bam-7-link")
        XCTAssertTrue(app.staticTexts["Chưa đăng nhập PikPak"].exists)
    }
}
