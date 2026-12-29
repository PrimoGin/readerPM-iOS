import XCTest

/// Bấm thử giao diện mới của Bản 20 (màu theo icon, mẫu Lucian), mỗi bước chụp một ảnh.
final class LookTests: XCTestCase {
    private let app = XCUIApplication()

    private func shoot(_ name: String) {
        let folder = ProcessInfo.processInfo.environment["OUT"] ?? "/tmp"
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("bam-l-" + name + ".png"))
    }

    private func any(_ words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    private func button(_ words: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    @discardableResult private func tap(_ words: String, _ wait: Double = 10, then rest: Double = 1) -> Bool {
        let it = button(words)
        let found = it.waitForExistence(timeout: wait)
        XCTAssertTrue(found, "không thấy nút \(words)")
        if found { it.tap() }
        Thread.sleep(forTimeInterval: rest)
        return found
    }

    private func start(_ extra: [String]) {
        app.terminate()
        app.launchArguments = ["-movies.lookUp", "NO", "-the-dung", "YES", "-giu-nut", "YES"] + (ProcessInfo.processInfo.environment["NEN"] == "1" ? ["-look.scheme", "1"] : []) + (extra.contains("--tu-do") ? [] : ["-library.source", "Trên máy"]) + extra
        app.launch()
    }

    /// Chạm bằng toạ độ tính theo phần màn hình, như ngón tay.
    private func touch(_ x: Double, _ y: Double) { app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap() }

    func test1Library() {
        continueAfterFailure = true
        start(["-tab", "0", "--tu-do"])
        tap("Trên máy", 25)
        XCTAssertTrue(button("mau").waitForExistence(timeout: 25))
        shoot("01-tren-may")
        tap("NAS", then: 0.25)
        shoot("02-nas-dang-truot")
        tap("PikPak")
        shoot("03-pikpak")
        tap("Telegram")
        shoot("04-telegram")
        tap("Trên máy")
        XCTAssertTrue(button("mau").waitForExistence(timeout: 8), "quay lại Trên máy mà không thấy file")
        tap("Thêm phim hoặc nguồn")
        shoot("05-menu-them")
        tap("Thêm NAS", then: 3)
        shoot("06-them-nas")
        XCTAssertTrue(app.switches["Dùng HTTPS"].exists || any("Địa chỉ").exists, "bấm Thêm NAS mà không mở bảng")
    }

    func test2FileMenu() {
        continueAfterFailure = true
        start(["-tab", "0"])
        tap("mau", 25)
        XCTAssertTrue(any("ghi-chu").waitForExistence(timeout: 10))
        shoot("10-thu-muc")
        let more = app.buttons.matching(NSPredicate(format: "label == 'Việc khác' AND value CONTAINS 'ghi-chu'")).firstMatch
        XCTAssertTrue(more.exists, "không có nút ⋯")
        more.tap()
        sleep(1)
        shoot("11-bang-viec")
        tap("Xoá khỏi máy", then: 1.5)
        shoot("12-hop-xoa")
        XCTAssertTrue(app.buttons["Xoá"].firstMatch.exists, "không thấy hộp xoá")
        app.buttons["Xoá"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 0.35)
        shoot("13-thung-rac")
        sleep(2)
        shoot("14-the-bao")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'ghi-chu'")).firstMatch.exists, "xoá rồi mà còn trong danh sách")
        tap("Hoàn tác", 10, then: 0.6)
        shoot("15-hoan-tac")
        XCTAssertTrue(any("ghi-chu").waitForExistence(timeout: 5), "hoàn tác mà file không về")
        // Đánh dấu rồi để thẻ báo tự tắt: dấu phải còn nguyên.
        start(["-tab", "0", "-the-dung", "NO"])
        tap("mau", 25)
        app.buttons.matching(NSPredicate(format: "label == 'Việc khác' AND value CONTAINS 'chuong'")).firstMatch.tap()
        sleep(1)
        tap(any("Bỏ đánh dấu đã xem").exists ? "Bỏ đánh dấu đã xem" : "Đánh dấu đã xem", then: 1)
        shoot("17-da-xem")
        let marked = app.images["Đã xem"].exists || any("Đã xem").exists
        sleep(8)
        XCTAssertEqual(marked, app.images["Đã xem"].exists || any("Đã xem").exists, "thẻ báo tắt thì dấu đã xem bị đổi lại")
        // Huỷ thì không mất gì.
        more.tap()
        sleep(1)
        tap("Xoá khỏi máy", then: 1.5)
        tap("Huỷ", 3)
        XCTAssertTrue(any("ghi-chu").exists)
        tap("ghi-chu", then: 2)
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 5), "file lấy lại không đọc được")
        shoot("16-doc-lai")
    }

    func test3Settings() {
        continueAfterFailure = true
        start(["-tab", "3"])
        sleep(3)
        shoot("20-cai-dat")
        app.swipeUp()
        sleep(1)
        shoot("21-cai-dat-cuon")
        start(["-tab", "3", "--screen", "phu-de"])
        sleep(3)
        shoot("22-phu-de")
        let one = app.switches["Bỏ dòng chỉ có tiếng rên, thở"].firstMatch
        let toggle = one.exists ? one : app.switches.firstMatch
        let before = toggle.value as? String
        toggle.tap()
        sleep(1)
        XCTAssertNotEqual(before, toggle.value as? String, "bấm công tắc mà không đổi")
        shoot("23-cong-tac")
        toggle.tap()
        start(["-tab", "3", "--screen", "speed"])
        sleep(3)
        shoot("24-dong-ho")
        tap("Bắt đầu đo", then: 5)
        shoot("25-dang-do")
        sleep(9)
        shoot("26-do-xong")
    }

    func test4Player() {
        continueAfterFailure = true
        start(["-tab", "0"])
        tap("mau", 25)
        tap("chuong", then: 5)
        if !button("Tạm dừng").exists { touch(0.5, 0.3) }
        XCTAssertTrue(button("Tạm dừng").waitForExistence(timeout: 4))
        shoot("30-phim")
        for _ in 0..<6 where !button("Phát").exists {
            if button("Tạm dừng").exists { button("Tạm dừng").tap() } else { touch(0.5, 0.3) }
            sleep(1)
        }
        XCTAssertTrue(button("Phát").exists, "bấm tạm dừng mà phim vẫn chạy")
        shoot("31-dung")
        let bar = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Vị trí phim'")).firstMatch
        XCTAssertTrue(bar.exists, "không thấy thanh tua")
        let was = bar.value as? String
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).press(forDuration: 0.1, thenDragTo: bar.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)))
        sleep(1)
        XCTAssertNotEqual(was, bar.value as? String, "kéo thanh tua mà giờ không đổi")
        shoot("32-sau-tua")
        tap("Tốc độ")
        shoot("33-bang-toc-do")
        tap("1,5x", 3, then: 1.5)
        XCTAssertTrue(button("Tốc độ 1,5x").waitForExistence(timeout: 4), "chưa đổi tốc độ")
        shoot("33b-dong-bang")
        tap("Phụ đề", then: 1.5)
        shoot("33d-the-phu-de")
        tap("Chỉnh chữ", 4, then: 1.5)
        shoot("33e-chinh-chu")
        tap("Chỉnh chữ", 4) // dòng tiêu đề có mũi tên quay lại
        // Nút ⋯ của trình phát cũng tên "Thêm": lấy dòng nằm trong thẻ.
        app.buttons.matching(NSPredicate(format: "label == 'Thêm'")).allElementsBoundByIndex.last?.tap()
        sleep(2)
        shoot("33f-them")
        XCTAssertTrue(button("Máy nghe bằng").exists, "bấm Thêm mà không sang trang")
        touch(0.1, 0.75)
        sleep(1)
        XCTAssertFalse(button("Máy nghe bằng").exists, "chạm ra ngoài mà thẻ còn mở")
        for name in ["Đóng", "Xoay màn hình", "Phụ đề", "Âm thanh", "Thêm", "Tới 10 giây", "Phát", "Tập kế"] {
            let all = app.buttons.matching(NSPredicate(format: "label == %@", name))
            print("BAM-TEP", name, "có \(all.count), bấm được \(all.firstMatch.isHittable), khung \(all.firstMatch.frame)")
        }
        app.buttons["Thêm"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(2)
        shoot("33c-menu")
        tap("Lặp một đoạn", 4, then: 1.5)
        shoot("33g-lap")
        XCTAssertTrue(button("Đặt cuối").exists, "không thấy nút đặt cuối đoạn")
        tap("Thôi lặp đoạn", 4)
        app.buttons["Thêm"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(2)
        tap("Thu nhỏ trong app", 4, then: 2)
        shoot("34-thu-nho")
        // Ném lên góc trái trên, rồi ném vào mép phải cho giấu đi.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.84)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.3)))
        sleep(1)
        shoot("35-nem-goc")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.15)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.4)))
        sleep(1)
        shoot("36-giau-mep")
        touch(0.97, 0.15)
        sleep(1)
        shoot("37-keo-ra")
    }

    /// Thanh dưới: chạm đúng vào chữ vẫn đổi màn, chạm lại tab đang mở thì về màn đầu.
    func test5Bar() {
        continueAfterFailure = true
        start(["-tab", "0"])
        tap("mau", 25)
        XCTAssertTrue(app.navigationBars["mau"].waitForExistence(timeout: 5))
        touch(0.13, 0.968)
        sleep(1)
        XCTAssertFalse(app.navigationBars["mau"].exists, "bấm lại Thư viện mà không về màn đầu")
        touch(0.63, 0.968)
        sleep(1)
        XCTAssertTrue(app.textFields.firstMatch.exists, "bấm Tải về mà không qua")
        shoot("40-tai-ve")
        touch(0.38, 0.95)
        sleep(2)
        shoot("41-trinh-duyet")
        touch(0.88, 0.95)
        sleep(1)
        shoot("42-cai-dat")
        start(["-tab", "3", "-cuon", "web"])
        sleep(3)
        shoot("43-cuoi-trang")
    }

    /// Kính thật: kéo ngón tay dọc thanh dưới để đổi tab.
    func test7Glass() {
        continueAfterFailure = true
        start(["-tab", "3", "-cuon", "web"])
        sleep(5)
        shoot("70-cai-dat")
        let bar = app.tabBars.firstMatch
        print("BAM-TEP thanh", bar.exists, bar.frame)
        func spot(_ x: Double) -> XCUICoordinate { bar.exists ? bar.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.45)) : app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.95)) }
        spot(0.82).press(forDuration: 0.4, thenDragTo: spot(0.18), withVelocity: 160, thenHoldForDuration: 0.5)
        sleep(1)
        shoot("71-thu-vien")
        spot(0.18).press(forDuration: 0.4, thenDragTo: spot(0.6), withVelocity: 160, thenHoldForDuration: 0.5)
        sleep(1)
        shoot("72-tai-ve")
        spot(0.4).tap()
        sleep(2)
        shoot("73-trinh-duyet")
        spot(0.82).tap()
        sleep(1)
        app.swipeDown()
        sleep(1)
        shoot("74-cai-dat")
    }

    func test6Picture() {
        continueAfterFailure = true
        start(["-tab", "0"])
        tap("mau", 25)
        tap("anh-1", then: 2)
        shoot("50-anh")
        app.swipeLeft()
        sleep(1)
        XCTAssertTrue(app.staticTexts["2 / 2"].exists, "vuốt không sang ảnh 2")
        shoot("51-anh-2")
        app.swipeDown()
        sleep(2)
        shoot("52-vuot-xuong")
        if button("Đóng ảnh").exists { tap("Đóng ảnh") }
        XCTAssertTrue(app.navigationBars["mau"].waitForExistence(timeout: 5))
    }
}
