import XCTest

/// Bấm thử màn Mạng và DNS như Sơn làm trong video 26/12: chọn, quay ra, mở lại, tắt app mở lại.
final class SettingsTests: XCTestCase {
    private let app = XCUIApplication()

    private func shoot(_ name: String) {
        let folder = ProcessInfo.processInfo.environment["OUT"] ?? "/tmp"
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }

    private func button(_ words: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    private func start(_ extra: [String]) {
        app.terminate()
        app.launchArguments = extra
        app.launch()
    }

    /// Dòng "Mạng và DNS" ngoài Cài đặt, có ghi đang chọn gì.
    private func row(_ words: String, _ note: String) {
        let row = button("Mạng và DNS")
        XCTAssertTrue(row.waitForExistence(timeout: 15), note)
        XCTAssertTrue(words.isEmpty || row.label.contains(words), "\(note): đang ghi \(row.label)")
    }

    private func pick(_ name: String) {
        button("DNS cho trình duyệt").tap()
        let choice = button(name)
        XCTAssertTrue(choice.waitForExistence(timeout: 12))
        choice.tap()
        XCTAssertTrue(button("DNS cho trình duyệt").waitForExistence(timeout: 10))
        sleep(1) // chờ trang trượt về xong, bấm sớm thì máy bỏ qua
    }

    private func back() {
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
    }

    func testChoicesStay() {
        continueAfterFailure = true
        start(["-tab", "3", "-cuon", "web"])
        row("", "mở Cài đặt")
        for name in ["Cloudflare 1.1.1.1", "Google 8.8.8.8", "AdGuard không lọc"] {
            button("Mạng và DNS").tap()
            XCTAssertTrue(button("DNS cho trình duyệt").waitForExistence(timeout: 6))
            pick(name)
            back()
            row(name, "quay ra sau khi chọn \(name)")
            button("Mạng và DNS").tap()
            let now = button("DNS cho trình duyệt")
            XCTAssertTrue(now.waitForExistence(timeout: 6) && (now.label + " \(now.value ?? "")").contains(name), "mở lại sau khi chọn \(name): \(now.label) \(now.value ?? "")")
            back()
            sleep(1)
        }

        // Tắt tách gói rồi mở lại: không được kéo DNS về lựa chọn cũ.
        button("Mạng và DNS").tap()
        let cut = app.switches["Tách gói để qua chặn tên trang"]
        XCTAssertTrue(cut.waitForExistence(timeout: 6))
        cut.switches.firstMatch.tap()
        sleep(1)
        XCTAssertEqual(cut.value as? String, "0", "bấm mà chưa tắt")
        shoot("bam-dns-1")
        back()
        row("AdGuard không lọc", "sau khi tắt tách gói")
        XCTAssertFalse(button("Mạng và DNS").label.contains("tách gói"))
        button("Mạng và DNS").tap()
        XCTAssertTrue(cut.waitForExistence(timeout: 6))
        XCTAssertEqual(cut.value as? String, "0", "mở lại thì bật lại")

        // Tắt hẳn app, mở lại vẫn còn.
        start(["-tab", "3", "-cuon", "web"])
        row("AdGuard không lọc", "sau khi mở lại app")
        XCTAssertFalse(button("Mạng và DNS").label.contains("tách gói"))
        shoot("bam-dns-2")
    }

    func testOpensGoogle() {
        continueAfterFailure = true
        start(["-tab", "1", "-open", "https://www.google.com/"])
        let page = app.webViews.firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 20))
        XCTAssertTrue(page.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'google'")).firstMatch.waitForExistence(timeout: 30))
        XCTAssertFalse(app.staticTexts["Chưa mở được trang"].exists)
        shoot("bam-google")
    }
}
