import XCTest

/// Bấm thử Thư viện của Bản 15 với file mẫu do `thu.yml` chép sẵn vào máy: xem ảnh, đọc chữ, lưới, gom bản, danh sách, phim thu nhỏ, chương.
final class LibraryTests: XCTestCase {
    private let app = XCUIApplication()

    private func shoot(_ name: String) {
        let folder = ProcessInfo.processInfo.environment["OUT"] ?? "/tmp"
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }

    private func any(_ words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    private func button(_ words: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    private func tap(_ words: String, _ wait: Double = 10) {
        let it = button(words)
        XCTAssertTrue(it.waitForExistence(timeout: wait), "không thấy nút \(words)")
        if it.exists { it.tap() }
        sleep(1)
    }

    private func start(_ extra: [String] = []) {
        app.terminate()
        app.launchArguments = ["-tab", "0", "-library.source", "Trên máy", "-movies.lookUp", "NO", "-giu-nut", "YES"] + extra
        app.launch()
        XCTAssertTrue(button("mau").waitForExistence(timeout: 20), "không thấy thư mục mẫu")
        button("mau").tap()
        XCTAssertTrue(any("chuong").waitForExistence(timeout: 10), "không mở được thư mục mẫu")
    }

    /// Nút của trình phát tự ẩn sau 4 giây: chưa thấy thì chạm màn hình cho hiện lại rồi bấm.
    private func press(_ words: String, at spot: CGVector = CGVector(dx: 0.5, dy: 0.35)) {
        for _ in 0..<6 {
            if button(words).exists { return button(words).tap() }
            app.coordinate(withNormalizedOffset: spot).tap()
            if button(words).waitForExistence(timeout: 1.5) { return button(words).tap() }
        }
        XCTFail("không thấy nút \(words)")
    }

    func testViewers() {
        continueAfterFailure = true
        start()
        shoot("bam-tv-1-thu-muc")
        tap("anh-1")
        sleep(2)
        shoot("bam-tv-2-anh")
        app.swipeLeft()
        sleep(2)
        XCTAssertTrue(app.staticTexts["2 / 2"].exists, "vuốt không sang ảnh 2")
        tap("Đóng ảnh")
        tap("ghi-chu")
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 5), "không đọc được file chữ")
        shoot("bam-tv-3-chu")
        tap("Xong")

        // Hai bản cùng mã nằm chung một dòng, bấm vào thì hỏi.
        XCTAssertTrue(any("2 bản").exists, "không gom hai bản cùng mã")
        tap("ZZZQ-001")
        sleep(1)
        shoot("bam-tv-4-hai-ban")
        tap("Huỷ", 3)

        // Danh sách của tôi, đánh dấu đã xem.
        button("chuong").press(forDuration: 1.3)
        sleep(1)
        shoot("bam-tv-5-menu")
        tap("Thêm vào Danh sách")
        button("chuong").press(forDuration: 1.3)
        sleep(1)
        tap("Đánh dấu đã xem")
        shoot("bam-tv-6-da-xem")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
        shoot("bam-tv-7-thu-vien")
        tap("Danh sách của tôi")
        XCTAssertTrue(any("chuong").waitForExistence(timeout: 5), "phim không vào danh sách")
        shoot("bam-tv-8-danh-sach")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
        tap("Xem gì hôm nay")
        sleep(2)
        shoot("bam-tv-9-xem-gi")
        tap("Bỏ qua")
        shoot("bam-tv-10-bo-qua")
    }

    /// App Tệp có hiện thư mục readerPM để dời phim vào không: trước và sau khi app tạo sẵn "Phu de".
    func testFilesApp() {
        continueAfterFailure = true
        let files = XCUIApplication(bundleIdentifier: "com.apple.DocumentsApp")
        func look(_ name: String) -> Bool {
            files.terminate()
            files.launch()
            sleep(4)
            for word in ["Continue", "Browse", "Browse"] {
                let it = files.buttons[word].firstMatch
                if it.waitForExistence(timeout: 8) && it.isHittable { it.tap() }
                sleep(2)
            }
            let phone = files.cells.matching(NSPredicate(format: "label CONTAINS 'On My iPhone'")).firstMatch
            if phone.waitForExistence(timeout: 8) { phone.tap() }
            sleep(3)
            shoot("bam-tep-" + name)
            return files.cells.matching(NSPredicate(format: "label CONTAINS 'readerPM'")).firstMatch.exists
        }
        print("BAM-TEP truoc khi mo app:", look("1"))
        app.launchArguments = ["-tab", "0", "-library.source", "Trên máy"]
        app.launch()
        sleep(5)
        shoot("bam-tep-2")
        XCTAssertTrue(look("3"), "app Tệp không hiện thư mục readerPM")
    }

    private func cell(_ word: String) -> XCUIElement { app.cells.matching(NSPredicate(format: "label CONTAINS %@", word)).firstMatch }

    /// Bấm "Mở file" rồi chọn phim trong bảng của hệ thống, theo cả hai cách: mở thẳng file gốc và nhận bản chép.
    func testOpenFile() {
        continueAfterFailure = true
        for copies in [false, true] {
            app.terminate()
            app.launchArguments = ["-tab", "0", "-library.source", "Trên máy", "-movies.lookUp", "NO"] + (copies ? ["-chi-chep", "YES"] : [])
            app.launch()
            tap("Mở file", 30)
            sleep(4)
            let name = copies ? "chep" : "thang"
            shoot("bam-mo-\(name)-1")
            // Bảng mở ở "Recents" hoặc ở chỗ lần trước: đi tới thư mục mẫu, bước nào đã qua thì bỏ.
            let browse = app.buttons.matching(NSPredicate(format: "label == 'Browse' OR label == 'Duyệt'")).firstMatch
            for _ in 0..<2 where !cell("mau").exists {
                if browse.waitForExistence(timeout: 20) { browse.tap() }
                sleep(3)
            }
            for word in ["On My iPhone", "readerPM", "mau", "chuong"] {
                let isNeeded = word == "mau" || word == "chuong"
                let found = cell(word).waitForExistence(timeout: isNeeded ? 20 : 6)
                if isNeeded { XCTAssertTrue(found, "bảng chọn không có \(word)") }
                if found { cell(word).tap() }
                sleep(3)
                if word != "chuong" { shoot("bam-mo-\(name)-\(word == "mau" ? "mau" : word == "readerPM" ? "app" : "may")") }
            }
            shoot("bam-mo-\(name)-2")
            let open = app.buttons.matching(NSPredicate(format: "label == 'Open' OR label == 'Mở'")).firstMatch
            if open.waitForExistence(timeout: 5) { open.tap() }
            sleep(7)
            shoot("bam-mo-\(name)-3")
            XCTAssertFalse(button("Mở file").exists && button("Mở file").isHittable, "chọn xong mà phim không phát (\(name))")
        }
    }

    /// Tìm rồi mở một thư mục trong kết quả: ô tìm không được đè lên thanh tiêu đề, quay lại vẫn còn chữ đã gõ.
    func testSearch() {
        continueAfterFailure = true
        app.launchArguments = ["-tab", "0", "-library.source", "Trên máy", "-movies.lookUp", "NO"]
        app.launch()
        tap("Tìm kiếm", 20)
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8), "không thấy ô tìm")
        sleep(1)
        shoot("bam-tim-1")
        field.typeText("mau")
        sleep(1)
        shoot("bam-tim-2")
        tap("mau", 40)
        sleep(2)
        shoot("bam-tim-3")
        XCTAssertTrue(app.navigationBars["mau"].exists, "không vào được thư mục")
        XCTAssertFalse(app.textFields.firstMatch.exists, "ô tìm còn nằm trên thư mục")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "bàn phím còn mở")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
        XCTAssertEqual(app.textFields.firstMatch.value as? String, "mau", "quay lại mất chữ đã gõ")
        shoot("bam-tim-4")
    }

    func testZSmallPlayer() {
        continueAfterFailure = true
        start(["-library.grid", "YES"])
        shoot("bam-nho-1-luoi")
        tap("chuong")
        sleep(5)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).tap()
        sleep(1)
        shoot("bam-nho-2-phim")
        press("Chương")
        sleep(1)
        shoot("bam-nho-3-chuong")
        tap("Đoạn giữa", 4)
        sleep(1)
        press("Tạm dừng") // dừng thì nút không tự ẩn
        sleep(1)
        // Công cụ thử hay báo nhầm nút này không bấm được, nên chạm thẳng vào chỗ của nút.
        app.buttons["Thêm"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(1)
        tap("Thu nhỏ trong app", 4)
        sleep(2)
        shoot("bam-nho-4-thu-nho")
        app.tabBars.buttons.element(boundBy: 3).tap()
        sleep(1)
        shoot("bam-nho-5-tab-khac")
        press("toàn màn hình", at: CGVector(dx: 0.7, dy: 0.83))
        sleep(2)
        shoot("bam-nho-6-to-lai")
    }
}
