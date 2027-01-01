# HANDOFF – readerPM-iOS

Bàn giao cho phiên làm app iPhone. Viết 22/12/2026 11:30. **Đọc mục 0 trước.**
Không ghi token, mật khẩu, khoá API vào file này hay vào repo; chỉ ghi tên secret.

## 0. Bắt đầu ở đây
### ▶ Nhánh (từ 31/12/2026 20:42, Sơn chốt, giống bên Android)
| Nhánh | Để làm gì | Đẩy mã lên thì |
|---|---|---|
| **`dev`** | viết mã, HANDOFF; **làm việc ở đây** | không dựng gì |
| **`main`** | chỉ khi Sơn nói "build" | dựng, phát hành Bản kế tiếp, xoá bản cũ thứ tư |

- **Dựng:** commit hết trên `dev`, chạy bài thử đạt, rồi `git push origin dev:main` (đi thẳng, không sửa trực tiếp trên `main`). Chờ bằng `tools/dung.sh`, xong thì `tools/kiem-ipa.sh <số bản>`.
- **Không cần `[skip ci]` trên `dev` nữa.** Commit cuối đem đi dựng mà có `[skip ci]` thì GitHub KHÔNG dựng. Lời các commit từ bản trước chính là ghi chú phát hành; commit bắt đầu bằng "HANDOFF", "Bài thử", "Sửa bài thử" không vào ghi chú.
- Phiên không đẩy được vào `main`: vào Actions → "Dựng ipa" → Run workflow, chọn nhánh `dev` (hoặc `gh workflow run build.yml --ref dev`). Cách này cũng phát hành như thường. Sau đó `main` đứng sau `dev` một đoạn; lần dựng tới đẩy lên là kịp, đừng đẩy riêng kẻo dựng thêm bản.
- Không có nhánh bản thử như Android: mỗi lần dựng là một bản đánh số, bản cũ vẫn còn để quay lại.
- Còn hai nhánh nháp `thu-kinh` và `claude/ios-adblock-yjd8lw`: nội dung đã có trong `main` (mục 41, mục 55). Xoá được, chờ Sơn gật.

### ▶ Việc còn mở (01/01/2027, sau Bản 26)
1. Chờ Sơn thử **Bản 26** (18 việc, cuối mục 70, 71, 72), Bản 25 (danh sách cuối mục 68) và phần chưa thử của Bản 24 (mục 65), Bản 21 (mục 56).
2. Quét cả kho PikPak.
3. Chọn thư mục tải về, giới hạn bộ nhớ tạm.
4. Gom menu ⋯ của trình duyệt.
5. Moonshine tiếng Hàn, Trung, Việt.
6. Whisper turbo qua Groq (hay bịa chữ khi không có người nói; bên Android Sơn cũng chưa chọn).
7. Nghe và dịch giống app PikPak trên iPhone hơn: gói PikPak iOS 2.0.1 quá cũ, cần gói từ 2.3.0 mới biết họ làm sao.

8. Bài "cỡ và chỗ phụ đề trong phim" hỏng một lần trên máy Intel (lượt 53053712230, chữ cao hơn chỗ đặt khoảng 80 hàng), máy chip Apple đạt hai lần. Mã phần này không đổi từ Bản 25. Chạy riêng lại trên Intel (lượt 53063843759) thì đạt. Chưa rõ vì sao hỏng lần đó; gặp lại thì xem `PlayerModel.shownHeight` lúc mở lại phim.
9. Cả 56 lỗi ở mục 69 đã sửa và có trong Bản 26 (mục 70, 71, 72).

Mục 2–7 chưa viết, chờ Sơn chọn.

### ▶ Chuyển sang Claude Code (31/12/2026)
- `CLAUDE.md` ở gốc repo có cách làm việc và quy tắc. Công cụ kiểm thử trước đây nằm tạm trong máy của phiên cũ, nay ở `tools/` (có `tools/README.md`).
- Cần: `pip install tree-sitter tree-sitter-swift pillow`, lệnh `gh` có quyền chạy workflow. Trong Claude Code gọi được `thu.yml` bằng `gh api -X POST repos/PrimoGin/readerPM-iOS/actions/workflows/thu.yml/dispatches -f ref=dev -f "inputs[may]=macos-15" -f "inputs[bai]=..."` (`gh workflow run` bị chặn).
- Mã Android để đọc: `git clone -b dev --single-branch https://github.com/PrimoGin/readerPM` ra ngoài thư mục repo này.

### ▶ Trạng thái các bản
- **Bản mới nhất: Bản 26** (01/01/2027 07:52, thẻ `ban-26`, commit `af7d077`, CFBundleVersion 26, 57,5 MB, đã mở gói kiểm; Sơn: "Build"). Gồm mục 70, 71, 72. Releases còn 24, 25, 26. **ĐANG CHỜ SƠN THỬ** 18 việc ở cuối ba mục đó. Bản 27 phải chờ Sơn nói "build".
- **Bản 25** (31/12 17:51, thẻ `ban-25`, commit `b7fad8c`, CFBundleVersion 25, 57,4 MB, đã mở gói kiểm; Sơn 16:22: "Làm thêm 4-5 và build luôn đi"). Gồm mục 66, 67, 68. Releases còn 23, 24, 25. **ĐANG CHỜ SƠN THỬ** danh sách cuối mục 68. Bản 26 phải chờ Sơn nói "build"; để dành: quét cả kho PikPak, chọn thư mục tải về và giới hạn bộ nhớ tạm, gom menu ⋯ trình duyệt, Moonshine Hàn, Trung, Việt, Whisper turbo qua Groq.
- **Mã Android đọc ở nhánh `dev`** (từ 31/12 20:38, xem mục 4). Đã đối chiếu tới `671c522` (31/12 20:34, Android 4.9.2): không có mục nào mới cần chép. Màn mô hình bên đó (15ct) làm theo bản iOS; 15cu là đo TinyASR tiếng Việt, kém BKAI.
- **Bản 24** (30/12 23:25, thẻ `ban-24`, commit `6dbda80`, CFBundleVersion 24, 57,4 MB, đã mở gói kiểm; Sơn 22:49: "em check, viết và build"). Gồm mục 65. Releases còn 22, 23, 24. **ĐANG CHỜ SƠN THỬ:** Haas-ja 1.5 trên phim thật so với Cohere Nano và PikPak iOS, lưu phụ đề rồi gửi file, các mục còn lại của Bản 23. Bản 25 phải chờ Sơn nói "build"; để dành ở cuối mục 64.
- **Bản 23** (30/12 22:07, thẻ `ban-23`, commit `eb3d5d6`, CFBundleVersion 23, 57,3 MB, đã mở gói kiểm; Sơn 21:35: "Build"). Gồm mục 60–63: TinyASR, câu dài hơn cho TinyASR và Nano, dòng "iPhone nghe, Gemini dịch", mọi tiếng iPhone hỗ trợ, "iPhone nghe" không cắt giữa từ, SubtitleCat chỉ điền mã phim, PikPak hết dính chữ. Releases còn 21, 22, 23. **ĐANG CHỜ SƠN THỬ:** so bốn kiểu trên cùng đoạn phim Nhật, đổi tiếng ở bộ nghe iPhone, chép số đo, tìm SubtitleCat. Bản 24 phải chờ Sơn nói "build"; để dành: quét cả kho PikPak, chọn thư mục tải, gom menu ⋯ trình duyệt, Moonshine Hàn, Trung, Việt.
- **Bản 22** (30/12 14:14, thẻ `ban-22`, commit `05deab7`, CFBundleVersion 22, 56,8 MB; Sơn 12:31: "Viết rồi build đi em"). Gồm mục 57 và mục 59 (iPhone nghe và dịch). Releases còn 20, 21, 22. **ĐANG CHỜ SƠN THỬ** danh sách cuối mục 59, và các mục còn lại của Bản 21 (cuối mục 56). Bản 23 phải chờ Sơn nói "build"; để dành: quét cả kho PikPak, chọn thư mục tải, gom menu ⋯ trình duyệt.
- **Bản 21** (30/12 00:38, thẻ `ban-21`, commit `c0fdb8a`, CFBundleVersion 21, 56,7 MB, SDK iOS 26.2, đã mở gói kiểm; Sơn 29/12 23:21: "Xong thì build luôn mai a test"). Gồm mục 54, 55, 56. Releases còn 19, 20, 21. **ĐANG CHỜ SƠN THỬ** danh sách cuối mục 56; Bản 20 Sơn cũng chưa báo kết quả. Bản 22 phải chờ Sơn nói "build"; để dành: bộ nghe Apple, quét cả kho PikPak, chọn thư mục tải.
- **Từ Bản 21 dựng bằng Xcode 26** (`build.yml`, `thu.yml` đều có bước chọn).
- **Bản 20** (29/12 17:50, thẻ `ban-20`, commit `76bed83`, CFBundleVersion 20, 56,7 MB, đã mở gói kiểm; Sơn 13:24: "1-2-3-4-5-6-7-8, màu tối. Viết xong đạt thì build luôn"). Gồm mục 52, 53. Releases còn 18, 19, 20. **ĐANG CHỜ SƠN THỬ** danh sách cuối mục 53. Bản 21 phải chờ Sơn nói "build"; để dành: nền Kem, bộ nghe Apple.
- **Bản 19** (29/12 08:31, thẻ `ban-19`, commit `28afb92`, CFBundleVersion 19, 56,5 MB, đã mở gói kiểm; Sơn 07:48: "Build"). Gồm mục 49: PikPak nghe và dịch nhận đúng bản dịch máy chủ gửi về; phim đứng quá 20 giây thì ngắt kết nối. **CÒN CHỜ SƠN THỬ** PikPak nghe và dịch, và gửi số đo.
- **Bản 18** (29/12 05:38, thẻ `ban-18`, commit `63ec6a8`, CFBundleVersion 18, 56,5 MB, đã mở gói kiểm; Sơn 04:54: "BUILD"). Gồm mục 48: PikPak nghe và dịch hiện chữ ngay, bớt chờ, nút Chép số đo. Sơn thử 06:10: vẫn chậm, số đo ở mục 49.
- **Bản 17** (28/12 21:57, thẻ `ban-17`, commit `f0c7efd`, CFBundleVersion 17, 56,4 MB, đã mở gói kiểm; Sơn 21:43: "build"). Gồm mục 46 (hết văng khi tìm SubtitleCat trong trình phát) và mục 47. **CÒN CHỜ SƠN THỬ** danh sách cuối mục 47.
- **Bản 16** (28/12 16:16, thẻ `ban-16`, commit `de8f61f`, CFBundleVersion 16, đã mở gói kiểm; Sơn 15:03: "Dựng và build cả 4 đi em"). Gồm 4 việc ở mục 45. Kết quả thử ở mục 47.
- **Bản 15** (28/12 12:13, thẻ `ban-15`, commit `f36e536`, CFBundleVersion 15, 56,4 MB; đã mở gói kiểm, đủ thư viện, phông, Readability; Sơn 08:14: "Em viết hết từ 1 đến 27 luôn, build rồi test sửa sau"). Gồm mọi mục 1–27, xem mục 44. Sơn chưa báo kết quả thử, danh sách ở cuối mục 44.
- **Bản 14** (26/12 21:54, thẻ `ban-14`, commit `20a3815`, CFBundleVersion 14, 55,7 MB; đã mở gói kiểm, đủ thư viện; Sơn 21:34: "Build"). Gồm mục 41: trình duyệt đi thẳng trước, xin HTTP/3 khi mạng cắt TCP, hỏng mới qua cổng trong máy, cổng hỏng thì quay về đi thẳng. Releases còn 12, 13, 14. **ĐANG CHỜ SƠN THỬ** trên Wi-Fi nhà: bật Tự vượt chặn, mở lại trang hỏng hôm 26/12, còn hỏng thì gửi nhật ký mạng (Cài đặt → Duyệt web → Mạng và DNS). Phim của trang đó nhiều khả năng vẫn cần 4G (mục 40).
- **Bản 13** (26/12 18:14, thẻ `ban-13`, commit `5698aec`, CFBundleVersion 13, 55,7 MB; đã mở gói kiểm, đủ thư viện; Sơn 17:58: "build"). Gồm: mạng của trình duyệt và nhật ký mạng (mục 34, 37, 38), ba chỗ mạng theo Android mới nhất (mục 39), mục Cài đặt nhóm 1 và 2 (mục 36). **ĐANG CHỜ SƠN THỬ:** vào google.com và trang hay hỏng trên cả Wi-Fi lẫn 4G; đổi Wi-Fi sang 4G lúc đang xem trang; để app nằm nền vài phút rồi quay lại; đổi DNS và cách tách gói xem có lưu ngay không. Trang vẫn không vào thì Sơn bấm chép nhật ký mạng (trang lỗi, hoặc Cài đặt → Duyệt web → Mạng và DNS) gửi lại. Nhóm 3 ở mục 35 chưa được chọn. Releases giữ Bản 11, 12, 13. Muốn dựng Bản 14 phải chờ Sơn nói "build".
- **Sơn thử Bản 13 trên iPhone thật (26/12 18:39, iOS 27.0.1, Wi-Fi): "Anh vào được bình thường với ios".** Nhật ký: trang hiện sau 0,2–0,9 giây, app nằm nền 134 giây rồi quay lại vẫn vào được. **Nhưng lần này đang tắt tách gói, dùng DNS của máy và tắt Tự vượt chặn**, tức là đi thẳng như Safari, không qua cổng trong máy. Đường vượt chặn (mục 34, 37, 39), 4G và đổi mạng giữa chừng **chưa thử trên máy thật**; đã nhờ Sơn bật Tự vượt chặn, hỏng thì gửi nhật ký.
- **Bản 12** (25/12 01:10, thẻ `ban-12`, commit `d985d2e`, CFBundleVersion 12, 55 MB; đã mở gói kiểm, đủ thư viện; Sơn 24/12 23:31: "Xong rồi build luôn nhé, rồi sáng mai a test"). Gồm chặn quảng cáo ngang Android (mục 31) và bốn phần xem phim: chữ sớm muộn, cỡ và vị trí chữ, tự sang tập kế, bảng tên riêng (mục 32). **ĐANG CHỜ SƠN THỬ.**
- **Sơn gửi video lỗi mạng 26/12 13:33** (Bản 12): google.com không mở được trên cả Wi-Fi và 5G; màn DNS hiện lại lựa chọn cũ. Phân tích và phần sửa: mục 37.
- **Sơn báo 26/12 12:00: trình duyệt Bản 12 "vào mạng rất thất thường"** (nguyên nhân nghi: mục 33). Sơn 12:06: "Sửa đi". **Đã viết xong mã sửa và nhật ký mạng (mục 34), có trong Bản 13.** Giờ thì: nhờ Sơn dùng bình thường, lúc trang không vào thì vào Cài đặt → Duyệt web → Mạng và DNS → Xem và sao chép nhật ký, gửi lại.
- Mã Bản 12 đã vào `main` (25/12). Từ 25/12 tới 31/12 làm thẳng trên `main`; nay làm trên `dev`, xem đầu mục 0.
- **Bản 11** (24/12 12:19, thẻ `ban-11`, commit `200e5a2`, CFBundleVersion 11, 55 MB; đã mở gói kiểm; Sơn 11:30: "Em viết rồi build luôn đi, a test 1 thể"). Gồm mục 28, 29. Đã đạt bài thử giả lập (lượt 51510087356, 51513002186). **ĐANG CHỜ SƠN THỬ:** Cohere Nano trên iPhone thật (mục 27), dịch bằng khoá thật, chọn Gemini hoặc Groq.
- **Bản 10** (24/12 11:20, thẻ `ban-10`, commit `e64d8f0`, CFBundleVersion 10, 55 MB; đã mở gói kiểm). Gồm mục 27. Bài thử nghe và bộ dịch đạt trên cả hai loại máy giả lập (lượt 51499403340, 51499407038). **ĐANG CHỜ SƠN THỬ:** Cohere Nano trên iPhone thật (RAM, nóng máy, độ đúng trên phim thật), Gemini dịch trước với khoá thật.
- **Bản 9** (23/12 18:29, thẻ `ban-9`, commit `823950d`, CFBundleVersion 9, 55 MB; đã mở gói kiểm, đủ thư viện). Gồm mục 22, 23, 24. **ĐANG CHỜ SƠN THỬ.**
- Bản 8 (23/12, mục 21), Bản 7 (23/12, mục 18–20): xem dưới "Việc kế tiếp".
- Bản 6 (22/12, thẻ `ban-6`, Sơn 22:03 "ok thêm làm 3.4.5.6.7 và những cái ở trên em vừa nói rồi build bản 6"): mục 17. Đã qua bài thử giả lập, trừ cửa sổ nhỏ (giả lập không có). **ĐANG CHỜ SƠN THỬ.** Releases còn 4, 5, 6.
- Bản 5 (22/12, thẻ `ban-5`, Sơn 21:11 "Em dựng bản 5 đi"): Mạng và DNS, yt-dlp (mục 15). Đã qua bài thử trên iPhone giả lập. Sơn chưa báo kết quả.
- Bản 4 (22/12 21:07, commit `c758e15`, thẻ `ban-4`, Sơn cho dựng lúc 21:05): mọi thứ ở mục 14. Biên dịch qua ngay lượt đầu, gói đã kiểm. Sơn chưa báo kết quả. Workflow đã tự xoá Bản 1 (thẻ `test`), Releases còn 2, 3, 4.
- Bản 3 (22/12 16:12, commit `c1ea046`, thẻ `ban-3`, Sơn cho dựng lúc 16:09): thêm trình duyệt (mục 12) và tải về (mục 13). Gói đã kiểm, đủ hai thư viện. Lần dựng đầu lỗi ở `webView(_:contextMenuConfigurationForElement:)`: phải viết dạng `completionHandler`, không dùng `async`.
- Bản 2 (22/12 15:21, commit `a172cbc`, thẻ `ban-2`): giai đoạn 1 xong hết mã: PikPak, VLC, NAS, phụ đề rời và dịch, SubtitleCat, nút "+", tìm kiếm, Trên máy. Biên dịch được, **chưa chạy thử trên máy lần nào.** Bản 1 (`6181c5b`, thẻ `test`) còn giữ để so lỗi.
- Lần dựng đầu (`f9148c4`) thiếu `AMSMB2.framework` trong gói, mở là văng: **đừng cài bản đó**. Đã thêm `embed: true` và bước kiểm thư viện động trong workflow.
- Hằng số và SALTS khớp `PikPakApi.java`. **Chưa kiểm được:** giao diện, đăng nhập thật, trang xác minh, Keychain khi ký bằng Apple ID miễn phí.
- Các file trong `Sources/`:
  - `readerPMApp`, `RootView` (4 tab, tấm xác minh), `Theme` (màu), `Keychain`.
  - `PikPak/`: `PikPakAPI` (actor, gọi mạng), `PikPakSession` (phiên trong Keychain), `PikPakFile` (đọc JSON), `PikPakModel` (trạng thái cho giao diện), `CaptchaSheet`, `PikPakLoginForm`.
  - `Nas/`: `NasServer` (cấu hình, Keychain), `NasConnection` (dò đường, liệt kê, link phát), `TCPLink`, `FTPClient`, `WebDAVClient`, `NasModel` (danh sách máy, quét wifi), `NasViews` (danh sách, màn thêm/sửa).
  - `Local/`: `LocalFiles` (thư mục Documents, chép vào, xoá), `LocalView`. `PikPak/PikPakLinks` + `AddLinksSheet`: nút "+". `Library/SearchScreen`: tìm kiếm.
  - `Browser/`: `BrowserModel` (thẻ, lời nhắc), `BrowserTab` (WKWebView, luật mở trang, bắt video), `CaptureScript`, `HLSPlaylist`, `AdBlocker` + `FilterConverter`, `SavedPlaylist` (danh sách HLS lấy từ blob), `BrowserStore` (ghim, lịch sử), `BrowserView`.
  - `Browser/HLSProxy` (làm sạch HLS cho VLC), `Downloads/NasDownload` (tải từ NAS).
  - `Net/`: `WebTunnel` (proxy CONNECT trong máy), `SecureDNS` (hỏi DNS qua HTTPS), `ClientHello` (tách gói), `LocalPort`, `LocalServer`. `YtDlp/`: `YtDlp.swift`, `pybridge.c`. `python/rpm_ytdl.py`, `scripts/python.sh`, `scripts/embed_python.sh`. `SelfTest.swift` (chỉ bản Debug). `Settings/NetworkSettings`, `YtDlpRow`.
  - `Downloads/`: `DownloadManager` (danh sách, chạy hai việc một lúc), `FileDownload` (nhiều kết nối), `HLSDownload` (mẩu, giải mã, nối), `DownloadNet`, `DownloadJob`, `DownloadsView`, `ScreenAwake`.
  - `Subtitles/`: `SubtitleFile` (đọc srt/vtt/ass, đoán bảng mã, tiếng, khớp tên), `SubtitleModel` (tự bật, dịch trước, đưa câu lên hình), `TranslateFormat` (lời dặn, JSON, `parse`), `GroqClient`, `GeminiClient`, `Translators` (Groq trước), `SubtitleViews` (chữ trên hình, bảng Phụ đề, màn nhập khoá).
  - `Library/`: `LibraryView` (chọn nguồn), `Catalog` (cổng chung mọi nguồn: liệt kê, link phát, tập cùng thư mục), `FolderContent` (danh sách, thư mục con, sắp xếp). `Settings/SettingsView`.
  - `Player/`: `PlayerModel` (điều khiển VLC), `PlayerView` (nút, bảng chọn), `PlayerGestures` (cử chỉ), `ScreenOrientation` (xoay), `WatchHistory` (chỗ xem dở, `PlayItem`), `Playback` (mở/đóng).
  - `Assets.xcassets`: LaunchBg #15122B, AppIcon 1024×1024 nền kem #FFF3DC (con rồng giấy Sơn gửi).
- Sơn đã duyệt minh hoạ ("Minh họa đẹp, ok"), đã tạo repo này, máy là **iPhone 15 Pro** (chưa biết phiên bản iOS; máy ra đời với iOS 17 nên đặt tối thiểu iOS 17).
- Phiên cũ giữ lại cho app Android; **app iOS làm ở phiên mới**.
- Đánh số bản, ghi chú tự động và xoá bản cũ nhất đều đã chạy đúng (kiểm ở Bản 4).
- **Việc kế tiếp:**
  0. **ĐÃ PHÁT HÀNH BẢN 8 (23/12, Sơn 09:09: "Làm đủ và build bản 8 luôn đi em").** CFBundleVersion 8, đã mở gói kiểm. Gồm: Telegram đủ như Android (mục 21), phụ đề AI không mất câu cuối, NAS bận thì hỏi lại. **Chờ Sơn thử Bản 7 và 8:** phim 404 ở 30% có tải tiếp không, phụ đề AI, đăng nhập và nhắn tin Telegram, xem phim trên trang.
  - Sơn thử Bản 8 trên máy thật (23/12 12:59–13:20): đăng nhập PikPak, Telegram được; xem và tua phim Telegram OK; chat, nhắn tin OK. Đang thử phụ đề AI và phim 404 ở 30%.
  - **Bản 9 đã phát hành (23/12 18:29, 55 MB, thẻ `ban-9`), Sơn nói build lúc 18:14. Chờ Sơn thử:** link chia sẻ thật (có và không có mật khẩu), đổi bộ nghe giữa phim, Haas-ja trên máy thật, tải phim web tự lấy link mới.
  - Có trong Bản 9: link chia sẻ PikPak mở ra xem luôn như Android (mục 22). Sơn 13:20: "Có hiện nhưng không phải kiểu xem nhưng ko lưu (link share) như bên bản android".
  - Có trong Bản 9: chọn bộ nghe cho phim Nhật (mục 23), đã đạt trên giả lập. Máy của Sơn: iPhone 15 Pro (RAM 8 GB), iOS 27.
  - Có trong Bản 9: phụ đề AI không còn ra tiếng Anh ở phim Nhật; tải phim web tự lấy link mới (mục 24).
  - Lượt thử 51231734087 hỏng nhiều bài vì máy GitHub rớt mạng; các bài đó đạt ở lượt 51215168529, phần mạng giữa hai lượt không đổi. Màn chat: máy tự bấm, đạt.
  - Repo CÔNG KHAI từ 23/12 (Sơn tự chuyển) nên máy macOS miễn phí. Mọi thứ ghi vào HANDOFF, commit, nhật ký, ảnh thử ai cũng xem được: đừng ghi chuyện riêng của Sơn.
  - Máy `macos-15` hay hết chỗ (chờ 15 phút rồi bị huỷ); `macos-15-intel` có ngay nhưng chậm. `build.yml` mặc định dùng Intel. Thử vài bài: `gh workflow run thu.yml -f may=macos-15-intel -f bai="nghe tiếng|NAS"`; có chữ `bam-chat` thì máy tự bấm màn chat (`UITests/ChatTests.swift`) và chụp từng bước.
- Minh hoạ 6, 7, 8 (Đăng nhập, Xác minh, Cài đặt) Sơn đã duyệt 22/12 11:47.
- Quyết định 22/12 (Sơn): bắt đầu bằng khung + màn Main; NAS làm SMB, FTP, WebDAV cùng lúc; icon do Sơn gửi, nền kem.
- Sơn chốt thứ tự mới (22/12 11:42): PikPak → VLC cơ bản → **dựng lần đầu** (vẫn chờ Sơn nói build) → NAS → phụ đề và dịch. Đề xuất chưa làm đăng nhập bằng refresh token. Link chia sẻ PikPak và thêm link/magnet (máy chủ PikPak tự tải): làm cả hai bằng nút "+" ở Thư viện, **sau** bản dựng đầu.

**Câu mở đầu Sơn dán vào phiên mới:**
> Anh làm app readerPM cho iPhone. Repo PrimoGin/readerPM-iOS, nhánh dev. Em đọc CLAUDE.md và HANDOFF.md (mục 0, rồi các mục mới nhất ở cuối), tóm tắt trạng thái và việc còn mở cho anh chọn rồi làm tiếp. Mã Android để tham khảo ở PrimoGin/readerPM, nhánh dev, chỉ đọc. Nhớ: viết tiếng Việt, bàn với anh trước, chỉ dựng khi anh nói build, làm đến đâu ghi HANDOFF đến đấy.

## 1. Cách làm việc với Sơn
- Trả lời tiếng Việt, xưng em gọi anh. Bàn trước, đổi giao diện lớn thì vẽ minh hoạ trước.
- **Chỉ dựng khi Sơn nói "build".** Trước mỗi lần dựng phải hỏi lại một câu và chờ Sơn đồng ý, kể cả khi Sơn nói kiểu "làm luôn để build bản tới" (22/12 15:24: phiên Claude hiểu câu đó là cho phép nên dựng Bản 2, Sơn nhắc là chưa). Workflow chạy khi push `main`, nên làm trên `dev`, chỉ đẩy sang `main` khi được dựng. Gom việc rồi mới dựng.
- Làm đến đâu cập nhật HANDOFF đến đấy, kể cả mục 0.
- Nói rõ cái gì đã thử, cái gì chưa. Có gì chưa rõ mục đích thì hỏi trước, đừng từ chối ngay.
- App chỉ để Sơn tự dùng giải trí, không chia sẻ.
- Khoá, mật khẩu (PikPak, NAS, Gemini, Groq, Telegram api_id/api_hash): Sơn tự nhập trong app, lưu Keychain, không gửi qua chat, không cho vào log hay bản sao lưu.

**Ranh giới đã thống nhất:** không gắn bộ tìm phim/torrent (Torrentio, kho Stremio, "tự thêm nguồn rồi hiện bảng kết quả"); không lách giới hạn phía máy chủ PikPak; không phá DRM. Đoạn HLS có "đầu giả" trước byte 0x47 thì làm sạch chung cho mọi luồng, không viết riêng cho một trang: được.

## 2. Phạm vi Sơn chốt (22/12 11:18)
| Làm | Bỏ |
|---|---|
| PikPak, NAS, lõi VLC, phụ đề | Torrent |
| Dịch bằng API Gemini và Groq | Dịch trên máy (Hy-MT3) |
| Phụ đề AI: SenseVoice mặc định; Moonshine, Haas-ja (Bản 9), Cohere Nano (Bản 10) là tuỳ chọn | Qwen3, Parakeet |
| Trình duyệt bắt link, tải video | |
| Python + yt-dlp (Bản 5) | App tự cập nhật (yt-dlp thì có nút cập nhật riêng) |
| Telegram | |

Minh hoạ đã duyệt: https://claude.ai/artifact/UnrRBgVAYFknGXtbrC4Tty (riêng tư của Sơn), nguồn HTML ở `research/mockup/`:
- **Main**: tab nguồn PikPak / NAS / Telegram / Trên máy, hàng Tiếp tục xem, danh sách thư mục; thanh dưới Thư viện / Trình duyệt / Tải về / Cài đặt.
- **Browser**: bảng "Tìm thấy 2 video" có Xem ngay / Tải về và "Không đúng video? Đọc trang bằng yt-dlp".
- **Downloads**: ô dán link, Đang tải, Đã xong.
- **Ai**: Bộ nghe (Tự chọn / SenseVoice), Bộ dịch (Groq / Gemini, là lựa chọn), Hiện cả tiếng gốc, Chờ phụ đề khi tua.
- **Player**: nằm ngang, viên "AI · Groq", phụ đề hai dòng, Tốc độ / Khung hình / Khoá màn hình / Tập kế.
- Màu: nền #15122B, bề mặt #211D40, bề mặt 2 #2E2955, viền #3D3769, chữ #FFF4FA, chữ phụ #C9BCD9, nhấn #E6468E (nút #C42E73), nhấn 2 #B98AE0.

## 3. Thứ tự làm
1. PikPak, NAS, trình phát VLC, phụ đề, dịch Groq/Gemini.
2. Trình duyệt bắt link, tải về, thử yt-dlp.
3. Phụ đề AI: SenseVoice, Moonshine, Silero VAD.
4. Telegram (TDLib).

Việc cụ thể khi mở giai đoạn 1:
- [x] Thêm `Sources/Assets.xcassets` có màu **LaunchBg** (#15122B). **AppIcon**: khung đã có, chờ ảnh.
- [x] Viết app SwiftUI theo minh hoạ (bước 1: khung + màn Thư viện, dữ liệu mẫu). Xoá `Sources/.gitkeep`.
- [x] Icon: AppIcon.png 1024×1024 nền kem #FFF3DC (Sơn gửi, đã đặt vào asset)
- [x] (đã dựng, chưa thử máy) Bước 2: PikPak (đăng nhập, token, liệt kê, captcha).
- [x] (đã dựng, chưa thử máy) Bước 3: trình phát VLC cơ bản (phát phim PikPak), rồi dựng lần đầu khi Sơn nói build.
- [x] (đã dựng, chưa thử máy) Bước 4: NAS (SMB, FTP, WebDAV).
- [x] (đã dựng, chưa thử máy) Bước 5: phụ đề rời, dịch Groq/Gemini.
- [x] (đã dựng, chưa thử máy) Nút "+", tìm kiếm, tab "Trên máy".
- [x] (chưa thử máy) Tìm phụ đề trên SubtitleCat.
- Dựng lần đầu nên làm sớm (khi Sơn đồng ý) để biết VLC và SMB có biên dịch, liên kết được không.

## 4. Mã Android để chuyển sang (không dùng lại trực tiếp được)
**Nhánh đọc: `dev`** của `PrimoGin/readerPM` (Sơn chuyển 31/12/2026 20:38; trước đó là `claude/project-thread-4u05yu`, cùng lịch sử nên mã commit cũ ghi ở các mục dưới vẫn tra được). Chỉ đọc, không đẩy gì lên. `test/android` là bản thử, `main` là bản chính của họ.
Ở `PrimoGin/readerPM`, thư mục `app/src/main/java/com/sonhoang/pikpakreader/`:

| File | Cần lấy |
|---|---|
| `PikPakApi.java` | Đăng nhập, làm mới token, captcha, liệt kê, lấy link |
| `CaptchaActivity.java` | Trang xác minh, bắt `captcha_token` từ địa chỉ `xlaccsdk01:` |
| `Nas.java`, `NasFs.java` | NAS smb / ftp / webdav; thử địa chỉ wifi nhà trước rồi Tailscale |
| `Gemini.java`, `Groq.java` | Dịch, đếm lượt, chuyển mô hình |
| `SubFile.java`, `AutoSub.java`, `AutoSubUi.java` | Đọc phụ đề, phụ đề AI |
| `HlsGrab.java`, `HlsProxy.java`, `LocalServer.java` | Tải HLS, làm sạch đoạn cho VLC |

**PikPak, những chỗ dễ sai:**
- Hằng số (client id, version, SALTS, device id) và `captchaSign` chép nguyên từ `PikPakApi.java`; chữ ký là md5 nối lần lượt từng salt, thêm "1." ở đầu.
- Làm mới token có 3 cách gửi (không secret / secret + User-Agent rỗng / secret + User-Agent trình duyệt), nhớ cách chạy được (`refresh_mode`). `invalid_grant`, 4126, 4011 là token chết: đăng nhập lại bằng mật khẩu đã nhớ.
- Chỉ một yêu cầu làm mới token tại một lúc, các yêu cầu khác chờ (Swift: dùng actor, nhớ actor vẫn cho chen ở mỗi `await`, nên giữ chung một Task làm mới).
- Mã 16, 4121, 4122 hoặc HTTP 401: làm mới token rồi thử lại một lần. Mã 9, 4002, `captcha_invalid`: xoá captcha rồi thử lại một lần.
- Captcha trả về `url` thì mở WKWebView cho Sơn xác minh.
- `getFile` dùng `usage=CACHE`; thiếu link gốc thì hỏi lại `usage=FETCH`. Liệt kê có phân trang, sắp xếp kiểu "Tập 2" trước "Tập 10".

**Bản iOS khác Android ở đâu:**
- Trang xác minh chỉ nhận `captcha_token` ở địa chỉ `xlaccsdk01:` hoặc `xbase.cloud/callback`; Android nhận ở mọi địa chỉ có `captcha_token=`. Nếu xác minh xong mà app đứng yên thì xem chỗ này trước (`CaptchaSheet.isCallback`).
- Xác minh cho đăng nhập và cho kho tách riêng (`needCaptcha(signIn:)`), nên tự đăng nhập lại cũng qua được captcha.
- Sắp tên bằng `localizedStandardCompare`; thêm kiểu "Mới nhất trước" theo `modified_time`.
- Phiên cất một khối JSON `pikpak.session`, mật khẩu ở `pikpak.password` (Keychain). Cất hỏng thì vẫn chạy và báo ở Thư viện.

**Dịch:**
- Gemini: hỏi danh sách mô hình của khoá rồi xếp chuỗi theo `PLAN`; hết lượt ngày của một mô hình thì sang mô hình sau; ngày tính theo giờ Los Angeles; tắt/giảm "thinking", bị báo lỗi 400 về thinking thì gửi lại không kèm.
- Groq: mặc định `openai/gpt-oss-120b`, cách nhau ít nhất 2,5 giây; bị từ chối `response_format`/`reasoning` thì gửi lại không kèm.
- Dùng chung lời dặn `Gemini.system(...)` (tên Trung đọc Hán-Việt, tên Nhật romaji) và `salvage` khi trả lời bị cắt.

## 5. Thư viện đã xem
- **VLC:** gói SPM `tylerjonesio/vlckit-spm`, thẻ `3.6.0` (có thật). Sản phẩm **VLCKitSPM**, trong mã `import VLCKitSPM` (xuất lại MobileVLCKit). 14,5 MB nén. Giao diện 3.x: `drawable`, `time`, `media.length`, `currentVideoSubTitleIndex`, `addPlaybackSlave(_:type:enforce:)`, `videoAspectRatio` là `char*`.
- **SMB:** `amosavian/AMSMB2` 4.0.3, cần Swift tools 6.0 (Xcode 16 trở lên). `SMB2Manager(url:credential:)`, `connectShare(name:)`, `contentsOfDirectory(atPath:)` trả `[[URLResourceKey: Any]]`, `listShares()`. Chỉ dùng để duyệt; VLC có libsmb2 nên dự tính phát thẳng `smb://` (chưa thử). FTP, WebDAV chưa chọn cách làm.
- **Telegram:** TDLibFramework (Swiftgram) 1.8.71, gọi thẳng giao diện JSON.
- **Phụ đề AI:** sherpa-onnx 2.0.4 CÓ bản iOS dựng sẵn (release `xcframework` của k2-fsa), cùng onnxruntime 1.28.2. Cả ba thư viện khai ở `Packages/Libs/Package.swift`. Mô hình tải từ release `asr-models` của `PrimoGin/readerPM-Public-APK`.
- Cả .ipa ước 65–75 MB, chưa kể mô hình.

## 6. Bắt link và tải video
- iPhone dùng WebKit (WKWebView), không có `shouldInterceptRequest`. `research/capture/capture.js` chèn bằng WKUserScript (atDocumentStart, mọi khung, content world = page), gửi về `webkit.messageHandlers.media` dạng `{url,how,type,page,top}`. Cookie lấy từ WKHTTPCookieStore. Chặn quảng cáo bằng WKContentRuleList.
- `capture_test.py` chạy trên **Chromium, chưa phải WebKit**: 7/7 ca bắt được (m3u8 gốc, thẻ source, XHR kiểu hls.js, link không đuôi, iframe khác tên miền, worker, worker không đuôi). Không bắt được: worker không phải blob, trang chống hook, DRM. Chạy trong thư mục `research/capture`.
- **yt-dlp:** Python 3.13-b20 iOS (BeeWare Python-Apple-support) rút gọn + yt-dlp 2026.12.12 = **11,4 MB nén**, ~34 MB sau cài. Bộ rút gọn mới thử trên Linux, **chưa chạy trên iPhone**. YouTube cần bộ chạy JS: thử plugin yt-dlp-apple-webkit-jsi.
- yt-dlp chỉ đọc trang lấy link, app tự tải (cách của MDM). iOS không chạy chương trình con: ffmpeg phải là thư viện.

## 7. Dựng và cài
- Workflow: máy `macos-15` → đánh số bản → `xcodegen generate` → `xcodebuild` không ký → bỏ phần armv7 → kiểm thư viện động → đóng `readerPM-banN.ipa` → đăng release (private, tải phải đăng nhập GitHub).
- **Đánh số và giữ 3 bản (Sơn yêu cầu 22/12 15:11):** mỗi lần dựng là một release `ban-N`, có ghi chú thay đổi lấy từ tên các commit kể từ bản trước (bỏ commit bắt đầu bằng "HANDOFF"). Dựng bản 4 thì xoá bản 1, để Sơn lùi lại bản cũ mà dò lỗi. Vì vậy tên commit phải viết cho Sơn đọc hiểu. Số bản hiện ở cuối tab Cài đặt.
- **Bản 1** (`6181c5b`) mang thẻ `test` chứ không phải `ban-1`: GitHub không cho workflow gắn thẻ mới vào commit có file workflow cũ (403). Workflow coi `test` là số 1, dựng bản 4 thì xoá nó. Phiên Claude không sửa release trực tiếp được (403).
- Cài như readestPM: ký bằng Apple ID miễn phí, hạn 7 ngày, tối đa 3 app mỗi máy (SideStore/AltStore tính một).
- Bundle id `com.sonhoang.readerpm.ios`.
- Môi trường Linux của Claude không có trình dịch Swift, nên lỗi biên dịch chỉ biết khi CI chạy.
- Commit: `git -c user.name="Claude" -c user.email="noreply@anthropic.com" commit`.

## 8. Trình phát (bước 3) và việc cần thử trên máy
**Sơn chốt 22/12 12:15:** chạm đúp hai bên tua 10 giây; vuốt dọc trái chỉnh sáng, phải chỉnh tiếng; tự xoay theo chiều của phim; có nút xoay như readerPM.

- Xoay: luật của `PlayerRotate.java`. Chưa biết cỡ hình thì giữ nguyên, rồi phim cao đứng dọc, phim rộng nằm ngang (có tính góc xoay ghi trong file). Nút xoay ở thanh trên; đã bấm thì giữ theo tay cả khi sang tập kế, tới khi đóng trình phát. Ngoài trình phát app luôn đứng dọc.
- Có thêm như readerPM: giữ màn hình phát 2x; chạm tiếp ngay sau khi tua thì tua tiếp.
- Nhớ chỗ xem: luật của `Prefs.saveResume` (quá 15 giây mới nhớ; qua 90% và còn dưới 2 phút là xem xong). Xem tiếp bằng tuỳ chọn VLC `:start-time`.
- Link: phát file gốc trước, VLC báo lỗi thì thử link phát của PikPak. Chưa có HlsProxy, chưa có trình phát dự phòng.
- Âm lượng chỉnh qua thanh ẩn trong `MPVolumeView` (iOS không có API chính thức). Độ sáng trả lại như cũ khi đóng.
- Ra màn hình chính hoặc khoá máy thì phim tạm dừng. Hết phim thì đóng, không tự sang tập kế.
- Chưa làm: phụ đề AI.
- Tên hàm VLC đã đối chiếu header của đúng gói `vlckit-spm` 3.6.0.

**Thử lần đầu:** đăng nhập và xác minh; mở lại app còn đăng nhập không; vào thư mục con; phát mp4 và mkv; tua; đổi tiếng, phụ đề; phim dọc và ngang tự xoay, nút xoay; vuốt sáng/tiếng; khoá màn hình; đóng rồi "Tiếp tục xem"; tập kế; có cuộc gọi đến.

## 9. NAS (bước 4)
- Liệt kê: SMB bằng AMSMB2, WebDAV bằng PROPFIND, FTP tự viết trên Network.framework (EPSV/PASV, MLSD rồi LIST). **Phát: VLC nối thẳng tới NAS** (`smb://`, `ftp://`, `http(s)://`), không qua máy chủ trung gian như Android. Gói VLC có sẵn libsmb2, dsm, ftp, http.
- Tên và mật khẩu đưa cho VLC bằng `:smb-user`/`:smb-pwd`, `:ftp-user`/`:ftp-pwd`; WebDAV thì nằm trong địa chỉ. Không ghi địa chỉ này ra log.
- Đường đi: luật của `Nas.java` (wifi nhà 1,5 giây, rồi Tailscale 6 giây, nhớ hai phút). Lỗi giữa chừng thì dò lại một lần. Lúc bấm "Kiểm tra và lưu" chờ lâu hơn vì iPhone có thể đang hỏi quyền mạng cục bộ.
- Cả danh sách NAS nằm trong Keychain (`nas.servers`). Không có qBittorrent (torrent đã bỏ).
- Chưa có minh hoạ riêng cho NAS: danh sách ở tab NAS của Thư viện và ở Cài đặt, màn thêm/sửa theo các ô của `NasEditActivity`.
- Thư mục FTP tính từ thư mục đăng nhập (không thêm "/" ở đầu) để khớp cách VLC hiểu `ftp://`.
- **Cần thử:** quyền mạng cục bộ lần đầu; "Tìm NAS trong wifi nhà"; ba giao thức; tên thư mục có dấu; mật khẩu có ký tự lạ; ở ngoài qua Tailscale; tua phim nặng trên SMB; Tập kế và Tiếp tục xem với phim NAS.

## 10. Phụ đề và dịch (bước 5)
**Sơn chốt 22/12 13:07:** file phụ đề trùng tên phim thì tự bật, tiếng Việt trước; dịch Groq trước rồi Gemini; SubtitleCat để sau.

- Phụ đề rời do app tự vẽ (không qua VLC), nên dịch được và hiện hai dòng. ASS mất kiểu chữ. Đang bật file rời thì app giữ phụ đề trong phim ở trạng thái tắt.
- Khớp tên: phụ đề bắt đầu bằng tên phim, hoặc cùng SxxEyy, hoặc thư mục chỉ có một phim. File khác trong thư mục vẫn chọn tay được.
- Dịch là nút bật trong bảng Phụ đề, app nhớ lựa chọn; mặc định tắt cho khỏi tốn lượt. Phụ đề đã là tiếng Việt thì không dịch.
- **Chỉ dịch được file rời.** Phụ đề nằm trong mkv thì VLC chỉ hiện chứ không đưa chữ ra (readerPM cũng chỉ lấy được với phim đã tải về máy).
- Dịch trước 15 phút kể từ chỗ đang xem (Android dịch hết phim), mẻ 50 câu, mẻ gấp 20 câu. Bản dịch nhớ ở Caches/translations theo nội dung phụ đề.
- Groq bắt chờ quá 8 giây thì mẻ đó sang Gemini, để chữ kịp phim.
- Lời dặn mô hình giữ như Android, trừ câu "do máy nghe ra" chỉ dùng cho phụ đề AI (`heard: true`, giai đoạn 3).
- Khoá: Keychain `groq.key`, `gemini.key`; số lượt trong UserDefaults.
- **SubtitleCat** (`SubtitleCat.swift`, `SubtitleSearchSheet`): mở từ bảng Phụ đề, từ khoá gợi ý lấy từ tên file, chọn bản rồi chọn tiếng. File tải về cất ở Application Support/subtitles theo từng phim, lần sau mở lại tự bật; giữ tay vào dòng phụ đề để xoá. Không có bản tiếng Việt thì tải tiếng khác rồi dịch bằng Groq/Gemini (bỏ Google dịch của Android). Đã xem trang thật 22/12: link `/subs/<số>/<tên>.html` và `...-vi.srt` vẫn đúng; đọc HTML bằng regex, chưa thử trên máy.
- **Cần thử:** srt/ass/vtt, phụ đề tiếng Trung bảng mã cũ, tua rồi phụ đề có khớp không, nút Thử khoá, hết lượt Groq có sang Gemini không, mở lại phim có dùng bản dịch cũ không.

## 11. Nút "+", tìm kiếm, "Trên máy"
- **Nút "+"** (tab PikPak): dán nhiều link một lúc. `mypikpak.com/s/...` thì mở xem bên trong, chọn mục rồi lưu (`share/restore`, PikPak đặt ở "Pack From Shared"); link http, magnet, ed2k thì gửi PikPak tự tải (`UPLOAD_TYPE_URL`). Dưới có danh sách PikPak đang tải, 6 giây hỏi một lần. Link chia sẻ nay mở ra xem luôn, xem mục 22.
- **Tìm kiếm** (kính lúp): API PikPak trong mã Android không có lệnh tìm, nên app đi hết các thư mục (3 thư mục một lượt, tối đa 2000), giữ trong bộ nhớ 10 phút rồi lọc; gõ không dấu cũng ra. Kho lớn thì lần đầu lâu.
- **Trên máy:** thư mục Documents của app, thấy được trong app Tệp. Từ Bản 6: "Mở file", "Thêm thư mục" phát thẳng file gốc (`LinkedFiles`, bookmark); chép vào app là lựa chọn riêng trong nút ⋯. Giữ tay vào phim để xoá.
- Trang xác minh: tấm "Thêm link" tự hiện (`captchaInSheet`), RootView nhường.
- **Cần thử:** link chia sẻ có và không có mật khẩu; magnet; tìm trong kho lớn có bị PikPak chặn không; chép phim nặng từ Tệp, clip từ Ảnh; xoá phim.

## 12. Trình duyệt (giai đoạn 2, phần 1)
**Sơn chốt 22/12 15:37:** làm trình duyệt trước; làm như bên readerPM. **Tải nền thì Sơn không muốn bỏ hẳn:** phần Tải về phải giữ màn hình sáng khi đang tải, mở lại app thì tải tiếp. Trang Sơn hay xem là trang phim hoạt hình 3D; vẫn theo ranh giới mục 1: bắt link chung cho mọi trang, không viết riêng cho trang nào, không ghim sẵn.

- **Có:** nhiều thẻ (giữ 5 trang trong bộ nhớ, mở lại app còn thẻ), trang đầu với ô ghim và trang vừa xem, lịch sử, thanh địa chỉ có gợi ý, tìm trong trang, trang cho máy tính, giữ link để mở thẻ mới, chia sẻ, mở bằng Safari, chặn quảng cáo, giữ cửa sổ bật lên và chuyển trang lạ (bấm lời nhắc để mở), link chia sẻ PikPak/magnet/ed2k mở tấm "Thêm vào PikPak".
- **Khác readerPM, iPhone không làm được hoặc chưa làm:** không đếm được số mục đã chặn. (Scriptlet, `:has-text`, nhận biết banner, chọn phần tử để ẩn: đã có, xem mục 17 và 31.) DNS riêng và tách gói: có từ Bản 5 (mục 15).
- **Chặn quảng cáo:** tải EasyList, ABPVN, uBlock, Peter Lowe (EasyPrivacy tắt sẵn vì nặng), đổi sang `WKContentRuleList`, 25.000 quy tắc một danh sách, danh sách hỏng thì chia đôi. Bản nháp Python thử trên danh sách thật ra khoảng 60.000 quy tắc chặn, 12.500 ẩn; đã thử bản Swift ngày 24/12: WebKit nhận hết (mục 31). Mỗi tuần tự làm mới.
- **Bắt video:** `capture.js` (chuỗi trong `CaptureScript.swift` phải giống `research/capture/capture.js`, thêm `ua`). Chạy lại bài thử Chromium 7/7. App đọc trước HLS để hiện chất lượng, độ dài; luồng có khoá bản quyền thì không cho phát.
- **Phát:** VLC, gửi kèm Referer và User-Agent. VLC 3 không nhận cookie nên trang đòi cookie có thể không phát được. Đoạn HLS có "đầu giả" chưa làm sạch (làm chung với phần Tải về). Phim web không lưu vào Tiếp tục xem.
- Tab Trình duyệt được xoay ngang (`ScreenOrientation.base`), các tab khác đứng dọc.
- **Cần thử:** bộ lọc nạp lần đầu mất bao lâu; trang có bị nhận ra không phải Safari không; bắt link; Xem ngay; đăng nhập trang; video toàn màn hình; mở lại app còn thẻ.

## 13. Tải về (giai đoạn 2, phần 2)
- **Nguồn:** nút Tải về trong bảng video của trình duyệt (HLS nhiều chất lượng thì chọn), dán link mp4/m3u8 ở tab Tải về, giữ tay vào file PikPak chọn "Tải về máy", file trang web đưa ra. NAS: từ Bản 4 (mục 14). Chưa có: DASH, YouTube (chờ yt-dlp).
- **Giữ sáng và tải tiếp (Sơn chốt):** đang tải thì màn hình không tắt. Rời app thì iOS cho thêm khoảng nửa phút, rồi dừng gọn; mở lại app tự tải tiếp. Anh bấm tạm dừng thì giữ nguyên tạm dừng.
- **File thường:** khúc 4 MB, 6 kết nối, dấu ở `plan.json`. Máy chủ không cho tải từng khúc thì tải một mạch, dừng là tải lại từ đầu.
- **HLS:** 6 kết nối, mỗi mẩu một file, giải mã AES-128, bỏ "đầu giả" trước byte 0x47 (chung cho mọi luồng), nối thành `.ts` hoặc `.mp4`; nối tới đâu xoá mẩu tới đó và ghi `joined.json`. Luồng trực tiếp và luồng có khoá bản quyền thì từ chối.
- **Không có ffmpeg.** Bản 3 để phim HLS là `.ts`; từ Bản 4 đổi sang `.mp4` bằng `Remux/ts2mp4.c` (mục 14). Tiếng riêng: fMP4 thì ghép bằng AVFoundation, không ghép được thì cất file ẩn `.<tên phim>.audio` cạnh phim và VLC mở kèm bằng `:input-slave`.
- Phần dở ở Application Support/downloads, xong thì chuyển vào thư mục readerPM (tab Trên máy). Danh sách không ghi cookie; lúc tải lấy lại từ trình duyệt.
- Tải bằng `URLSession` thường. Muốn tải cả khi khoá máy thì file thường có thể chuyển sang `URLSession` nền của iOS (một kết nối, HLS không làm được): chưa làm, hỏi Sơn nếu cần.
- **Cần thử:** tạm dừng, tiếp; khoá máy giữa chừng rồi mở lại; tắt hẳn app rồi mở lại; HLS có tiếng riêng; đầy bộ nhớ; tốc độ PikPak.

## 14. Bản 4 (đã dựng 22/12, chờ thử)
- **Kéo ngang để tua:** hết chiều ngang là 3 phút (phim ngắn hơn thì cả phim), như `PlayerGestures.java`; thả tay mới tua. Mép trên dưới 12% để cho hệ thống.
- **Xem ngay phim web:** mọi link HLS đi qua `HLSProxy` trước (danh sách viết lại trỏ về `127.0.0.1`, mẩu được tải với Referer và cookie, giải AES-128, bỏ đầu giả, giữ 12 mẩu trên đĩa, tải trước 3 mẩu). Hỏng, hoặc 25 giây chưa lên hình, thì VLC mở thẳng link gốc. Địa chỉ có mã ngẫu nhiên theo từng phim. Mẩu dài quá 5 phút thì không đi qua proxy. App ngủ lâu iOS thu cổng: `LocalServer` mở lại đúng cổng cũ.
- **Cookie:** `DownloadNet.request` lấy cookie theo đúng máy chủ của từng link, không gửi cookie trang này sang máy khác.
- **Tải từ NAS:** giữ tay vào file, "Tải về máy". SMB 3 kết nối riêng, khúc 4 MB; WebDAV như file web; FTP một kết nối, đứt thì `REST` tiếp. Mỗi lần tải dò lại đường wifi nhà / Tailscale. Mật khẩu không ghi vào danh sách tải.
- **Đổi `.ts` sang `.mp4`:** `Sources/Remux/ts2mp4.c` (tự viết, C thuần) chỉ đổi vỏ, không nén lại. Hình H.264, HEVC; tiếng AAC, MP3; nhiều rãnh tiếng; file tiếng TS riêng thì ghép chung. AC-3, Opus, luồng khoá, máy thiếu chỗ (lúc đổi cần gấp đôi dung lượng phim): giữ `.ts`. Đã thử trên Linux bằng ffmpeg: khung hình và tiếng giải mã ra giống hệt bản gốc; đồng hồ quay vòng, về 0 từng mẩu, quảng cáo khác cỡ hình, rác giữa mẩu, mất tiếng 5 giây, mất gói; 400 file phá ngẫu nhiên với ASan/UBSan không lỗi; 4,6 GB mất 8 giây. Sửa file này thì thử lại như vậy (`research/remux/`). Gọi từ Swift qua `Remux.swift` và bridging header trong `project.yml`.
- **Nhận ra HLS giấu mặt (chung cho mọi trang):** `capture.js` xem nội dung trả về của XHR, fetch, `createObjectURL`: thấy `#EXTM3U` thì báo là HLS, dù địa chỉ và kiểu file ghi gì; danh sách chỉ có trong bộ nhớ trang (blob:) thì gửi cả chữ, `SavedPlaylist` cất vào Application Support/playlists. `DownloadNet.head` đọc 1 KB đầu: bảng video sửa loại, `FileDownload` ném `IsPlaylist` để `DownloadManager` đổi sang tải HLS; ruột là ảnh, HTML, JSON thì từ chối. Thêm header Origin như `PlayerActivity.java`. Thử Chromium 12/12 ca (thêm 5 ca giấu), trang thường không báo nhầm; chưa thử WebKit.
- **Không nhận nhầm là trực tiếp:** thiếu `#EXT-X-ENDLIST` thì hỏi lại sau vài giây, danh sách đứng yên là phim trọn (cả bảng video lẫn lúc tải); khi đó lưu một bản chép có dấu kết thúc, địa chỉ tuyệt đối (`HLSPlaylist.complete`, `FoundVideo.copy`) để xem và tải. `capture.js` gửi kèm chữ danh sách trang đã nhận (`known`): máy chủ không đưa cho app, hoặc đưa ngắn hơn, thì dùng bản của trang. Đọc không được thì bảng ghi rõ lý do.
- **Mẩu nằm ở kho ảnh:** `HLSDownload.clean` thấy đầu là ảnh thật thì tìm chỗ bắt đầu phim xa tới 4 MB (trước 64 KB); máy chủ trả 403 thì `DownloadNet.piece` thử lại không gửi Referer, Origin.
- **Màn Tải về** ghi rõ phim nằm ở Thư viện → Trên máy / app Tệp → Trên iPhone → readerPM.
- **Ô địa chỉ:** lỗi do `opacity(0)` làm iOS không nhận chạm; giờ dùng chữ trong suốt.
- **Cần thử:** file MP4 tải về có lưu vào app Ảnh, mở bằng app khác được không; xem ngay ở trang giấu phim dưới dạng ảnh, tua, nghỉ rồi mở lại app; luồng có tiếng riêng; luồng trực tiếp; tải NAS cả ba kiểu, rời app rồi tiếp; kéo ngang có lẫn với vuốt dọc không.

## 15. Bản 5: Mạng và DNS, yt-dlp, bài thử tự động
- **Mạng và DNS** (Cài đặt → Duyệt web), chuyển từ `WebFrag`, `WebDoh`: proxy CONNECT ở 127.0.0.1, gắn vào `WKWebsiteDataStore.proxyConfigurations` và `URLSession` của phim web (iOS 17). PikPak, NAS, dịch phụ đề nối thẳng. Mặc định: tách gói bật (kiểu `both`), DNS của máy, tự vượt chặn bật (nối không được thì hỏi lại ở Cloudflare, hoặc Google nếu đang dùng Cloudflare).
- **Hai cái bẫy đã gặp, đừng quay lại:** (1) `NWParameters.PrivacyContext.requireEncryptedNameResolution` không đổi DNS thật, phải tự hỏi (`SecureDNS.lookup`, RFC 8484, đi qua chính proxy với địa chỉ số ghi sẵn). (2) `ProxyConfiguration.allowFailover = true` làm trang DNS đã chặn vẫn mở theo đường thường: phải để `false`.
- VLC mở thẳng link mp4 trên web (không phải HLS) chưa đi qua proxy.
- **yt-dlp:** Python 3.13 (BeeWare b20) + yt-dlp 2026.12.12, chỉ đọc trang lấy link (`rpm_ytdl.py`), app tự xem và tải. Nút "Đọc trang bằng yt-dlp" trong bảng video, và "Tìm video bằng yt-dlp" trong menu trang. Hình tiếng riêng (mp4 + m4a) thì tải hai file rồi ghép bằng AVFoundation. DASH chia mẩu, webm bị bỏ qua. YouTube chưa có bộ chạy JS nên có thể thiếu chất lượng hoặc lỗi (Sơn không cần). Cập nhật bằng nút ở Cài đặt (tải từ PyPI, kiểm mã băm), mở lại app mới có hiệu lực.
- Module `.so` của Python thành framework trong gói (`embed_python.sh`); phải dịch `.pyc` bằng đúng Python 3.13.
- **Bài thử trên iPhone giả lập:** `gh workflow run thu.yml`, khoảng 5 phút máy macOS, chạy `SelfTest.swift` và chụp màn hình (ảnh in base64 trong log, dòng `ANH`, vì tài khoản đã hết chỗ chứa artifact). 22/12: đạt hết, trừ Mullvad (máy GitHub không nối tới được, chưa rõ ở Việt Nam). Nên chạy trước mỗi lần dựng bản có mã khó. Bài thử cũng xác nhận phần Bản 4: HLS ra MP4, phim giấu trong ảnh xem ngay, tua và tải được.
- **ffmpeg:** chưa gắn. FFmpegKit bản cũ đã ngừng (1/2025); bản nối tiếp FFmpegKitNext (7/2026) chỉ phát hành mã nguồn, phải tự dựng. Hiện không cần: đổi `.ts` có `ts2mp4.c`, ghép hình tiếng có AVFoundation. Cần khi: webm/mkv, AC-3, đốt phụ đề, hoặc phụ đề AI phải đọc tiếng từ mọi loại file.

## 16. So với readerPM Android (22/12, để Sơn chọn)
- **Đã có:** PikPak, NAS, VLC, phụ đề rời, SubtitleCat, dịch Groq/Gemini, trình duyệt, chặn quảng cáo, DNS, tách gói, bắt video, HLS, yt-dlp, tải về, tua bằng kéo ngang.
- **Chưa có, làm được:** Telegram; phụ đề AI; khoá app; màu giao diện khác; xem trước ảnh, đọc file chữ; "Tải tạm"; Lưu rồi phát link chia sẻ. (Hẹn giờ, PiP, kín đáo, ẩn phần tử, lọc riêng, dung lượng, đo tốc độ, thông tin phim, qBittorrent: đã có ở Bản 6.)
- **Bỏ theo ý Sơn:** torrent trên máy, dịch trên máy, mô hình AI nặng, app tự cập nhật, tìm torrent.

## 17. Bản 6
- **File gốc ngoài app** (`Local/LinkedFiles`): nguồn `PlayItem.Source.linked`, `server` là mã mục. File lẻ thì iOS không cho thấy file bên cạnh (không có Tập kế, phụ đề rời); thêm cả thư mục thì có. File iCloud chưa tải thì chờ `NSFileCoordinator`. Có khai báo kiểu file nên "Mở bằng readerPM" từ app Tệp cũng phát thẳng. Video trong app Ảnh vẫn phải chép.
- **Đổi .ts cũ** (`Local/TSConverter`): giữ tay vào file .ts trong thư mục readerPM; chỉ xoá bản cũ sau khi bản mới đã nằm đúng chỗ.
- **Hẹn giờ tắt, cửa sổ nhỏ:** nút ⋯ trên trình phát. PiP (`Player/FloatingWindow`): VLC 3 không có PiP nên chuyển tạm sang AVPlayer rồi trả về; chỉ MP4, MOV, HLS qua http hoặc file trên máy; không SMB, FTP, MKV; không hiện phụ đề rời. **Chưa thử được ở đâu** vì giả lập không hỗ trợ.
- **Kín đáo** (`Settings/Privacy`): `.secret()` làm mờ; che màn khi rời app; ẩn "Vừa xem" trong trình duyệt.
- **Trình duyệt:** chọn phần tử để ẩn (`PickerScript`, từ `PICKER_JS`), quy tắc riêng (danh sách WebKit tên `own`), danh sách lọc bằng link.
- **Công cụ:** Dung lượng (`Tools/StorageScreen`), Đo tốc độ (`Tools/SpeedScreen`; Cloudflare từ chối `bytes` từ 100 MB nên dùng 50 MB).
- **Thông tin phim** (`Movies/`): từ `JavCode`, `MetaFetcher`; r18.dev, JavBus, dịch bằng Google. Giữ tay vào phim → Thông tin phim. Ảnh bìa trong danh sách tắt sẵn (Cài đặt), vì bật lên là gửi mã phim ra ngoài.
- **qBittorrent trên NAS** (`QBit/`): khai báo ở phần sửa NAS (cổng, tên, mật khẩu, lưu Keychain cùng NAS); màn hình ở tab Tải về; magnet gửi được về NAS từ bảng "Thêm vào PikPak". Chưa có chọn file trong torrent, xem khi đang tải.
- **Bài thử** thêm NAS FTP, WebDAV và qBittorrent giả (`research/may-gia`). SMB chưa có máy giả (Sơn dùng SMB, đã thử Bản 3 ổn; phần tải SMB về máy chưa ai thử).

**Dựng từ phiên Claude:** `gh workflow run build.yml` để chạy; xem release bằng `gh api repos/PrimoGin/readerPM-iOS/releases` (`gh release` dùng GraphQL nên bị chặn). Dựng xong phải mở .ipa kiểm tra trước khi báo Sơn.

## 18. yanhh3d.ee trả 404 (22/12 22:43)
- Sơn gửi ảnh: trong trang phát được, iOS ghi `tn172.muxed.mp4`, máy chủ `streamfree.vip`. Bảng tải: "Không còn file ở link này (404)". VLC: "không phát được phim này". Sơn không ghi thử ở bản nào.
- Mở trang bằng trình duyệt máy chủ: khung phim (nguồn "VIETSUB 1080 V2") tự chặn, báo "vui lòng tắt công cụ nhà phát triển (-3)". Trang cố ý chống soi và lấy phim ra ngoài: **dừng ở đó, không tìm cách lách.**
- Đoán, chưa kiểm: `muxed.mp4` do trang tự ghép trong khung (service worker), nên chỉ mở được trong trang.
- **Đã viết (Sơn 23:01 "Bâyh làm tiếp gì thì tranh thủ làm luôn a còn test"), chung cho mọi trang, chưa dựng:**
  - `Browser/PagePlayer.swift`: script chạy ở `WKContentWorld` riêng trong mọi khung, báo phim dài nhất đang phát (`PageFilm`), nhận lệnh `toggle`, `skip`, `rate`, `full` (`webkitEnterFullscreen`), `float` (`webkitSetPresentationMode`). `PageFilmCard` nằm đầu bảng video; nút phóng to tròn nằm cạnh nút "N video".
  - `BrowserTab.probe`: link `.file` trả 401/403/404/410 thì `refused` có mã, bảng ghi "Chỉ xem được trong trang", bỏ hai nút Xem ngay và Tải về.
  - Đang cửa sổ nhỏ thì đổi tab không dừng phim.
- Kiểm: `research/capture/film_test.py` (Chrome) đạt; giả lập đạt: phim trong khung, tua, 1,5x, toàn màn hình thật, link 404 nhận đúng mà link tốt không bị báo nhầm. **Chưa kiểm:** cửa sổ nhỏ (giả lập không có), chính trang yanhh3d, xoay ngang khi phóng to.

## 19. Phụ đề AI và Telegram (viết 22–23/12, chưa dựng bản cài)

**Phụ đề AI** (`Sources/Speech/`), chỉ mô hình nhẹ như Sơn chốt: SenseVoice (Trung, Anh, Nhật, Hàn, Quảng), Zipformer tiếng Việt, DPDFNet lọc nhạc, Silero cắt câu. Moonshine bỏ vì bản này luôn nghe trước, SenseVoice nghe tốt hơn.
- `SpeechModels`: tải từ release `asr-models` của readerPM-Public-APK, kiểm SHA-256, cất ở Application Support/models. Màn Cài đặt → Mô hình nghe.
- `SoundReader` + `pcm_tap.c`: một VLC thứ hai chạy ngầm, `sout` = `duplicate` (tiếng → `transcode` 16 kHz → `smem`; hình → `dummy`). Nhanh khoảng 300 lần thời gian thực trên Linux. Đừng bỏ nhánh `dummy`: `vcodec=none` làm lỗi luồng hình, `no-sout-video` làm MKV nhảy sai chỗ.
- **Mốc giờ, đã đo bằng tiếng có tần số theo giây (`research/tieng`):** VLC nhảy tới giữa MP4, HLS thì lùi về hình khoá, đầu mẩu mà không báo (lệch tới 13 giây). MP4 qua HTTP cỡ phim thật còn mất luôn tiếng (38/60 lần; file nhỏ thì hầu như không gặp nên phải thử bằng file lớn). `start-paused` không chữa được, trên iOS còn làm luồng mạng đứng im.
  - HLS: tính theo EXTINF. MKV: VLC đúng chỗ (lệch 0,12 giây). TS trên máy: đúng.
  - MP4: `mp4_sound.c` tự cắt rãnh tiếng (AAC có ADTS, AC-3, MP3) từ đúng giây cần, `SoundCuts` đưa cho VLC qua máy chủ trong máy. Linux: lệch dưới 0,03 giây ở 8 kiểu file, 40/40 lần qua VLC, 120.000 bản phá với ASan/UBSan không lỗi. Trên giả lập cũng đạt: lệch 0 ms qua mạng.
  - Loại khác (AVI, MP4 cắt mảnh, FTP): đọc từ đầu phim.
- `SpeechEngine.swift`: `Hearer` là một luồng riêng; 12 câu đầu cùng tiếng thì khoá SenseVoice ở tiếng đó. `HeardFilm`: phim trên máy nghe hết; phim trên mạng nghe trước tối đa 20 phút rồi dừng hẳn, còn dưới 12 phút thì đọc tiếp. Câu và bản dịch cất ở Application Support/nghe, mở lại phim tự bật.
- `SubtitleModel`: câu AI chen vào giữa nên bản dịch nhớ theo mã câu (`ids`), không theo thứ tự. `PlayerModel.checkReady`: đứng phim chờ khoảng 60 giây chữ, có nút "Xem luôn", tắt ở Cài đặt.
- PikPak: nghe từ bản nhỏ nhất PikPak đổi sẵn (`smallLink`) cho đỡ tốn mạng. HLS: `HLSProxy` giữ tới 400 mẩu để hai bên dùng chung.

**Telegram** (`Sources/Telegram/`): `TelegramLink` (luồng nhận JSON), `TelegramModel` (đăng nhập, chat, tìm), `TelegramFiles` (phát khi đang tải), `TelegramViews`.
- API ID, API hash nằm trong Keychain; dữ liệu TDLib khoá bằng chuỗi ngẫu nhiên trong Keychain. Giữ tối đa khoảng 2 GB phim xem tạm.
- Có: Phim / File / Ảnh trong từng chat, chủ đề của nhóm, tìm trong chat và mọi chat, xem ngay, tải về, Tiếp tục xem, tập kế, proxy t.me/proxy. Tin bị chặn lưu thì chỉ xem.
- Đọc và gửi tin nhắn: xem mục 21.
- Mở phim lưu bằng `chat:tin`, vì mã file của TDLib đổi theo phiên.

**Đã qua bài thử giả lập (chạy 51126405172):** tải mô hình, nghe tiếng Anh (17 câu, 66 giây tiếng mất 8 giây), Nhật, Việt; bật AI trong trình phát, chờ chữ, tua, mở lại có sẵn; TDLib mở và trả lời; phát file dần đúng từng byte.
**Chưa kiểm:** đăng nhập và phim Telegram thật (cần tài khoản của Sơn), dịch câu AI bằng khoá thật, tốc độ và độ nóng trên iPhone, SMB, PikPak thật, cỡ .ipa.

## 20. Tải HLS đứt giữa chừng vì 404 (23/12)
- Sơn thử Bản 6: tải tới khoảng 30% thì báo 404, bấm tải lại vẫn vậy. Nguyên nhân trong app: một mẩu bị từ chối là bỏ cả lượt tải; bắt lại link thì thành việc mới, tải từ đầu. Chưa biết trang nào, link hết hạn hay thiếu mẩu.
- Nay (`HLSDownload.Book`): mẩu bị 403, 404, 410 thì hỏi lại 2 lần, rồi hỏi lại danh sách để lấy địa chỉ mới, vẫn không được thì bỏ qua mẩu đó. Thiếu quá 2% (ít nhất 3 mẩu) hoặc 7 mẩu liền thì coi là link hết hạn. Gần xong mới thiếu thì hỏi lại một mẩu đã có để phân biệt.
- Link hết hạn: giữ phần đã tải, dòng tải có nút quả địa cầu mở lại trang (`DownloadJob.page`). Bắt lại cùng tên, cùng trang thì tải tiếp (`isSameFilm`); link mới được so một mẩu với phần cũ (`Joined.mark`, `isSame`), khác phim hoặc khác chất lượng thì làm lại từ đầu.
- Phần đầu fMP4 tải trước tiên. PikPak hết hạn link giữa chừng thì tự xin link mới.
- Bài thử: "HLS đứt giữa chừng" trong `SelfTest`.

## 21. Telegram đủ như Android (23/12)
Sơn 08:16 hỏi Telegram có giống yêu cầu bên Android không; Bản 7 mới có phần xem và tải phim. Sơn 09:09 chốt làm đủ.
- **`TelegramMessage`**: đọc một tin thành chữ có link, phim, ảnh, file, sticker, bình chọn, tin hệ thống. `TelegramText.door` quyết định link mở ở đâu: PikPak, magnet, ed2k vào bảng Thêm vào PikPak; t.me mở chat trong app; web mở ở tab Trình duyệt (`downloads.pageToOpen`).
- **`TelegramTalk`**: tải tin cũ, tin mới tới, nhảy tới tin, gửi chữ, ảnh, file, gửi lại, chuyển tiếp, xoá. `TelegramModel.follow` chuyển tin mới cho màn đang mở. `TelegramGets`: file tải để mở ngay trong app và mục "Đã tải".
- **`TelegramChatView`**: màn chat 4 phần Chat, Phim, Ảnh, File; nhóm chia chủ đề hiện danh sách chủ đề trước, có dòng "Tất cả". Danh sách tin LẬT NGƯỢC (tin mới nhất ở đầu) để tải thêm tin cũ không nhảy chỗ. Cuộn bằng `scrollPosition(id:)`, đừng dùng `ScrollViewReader` chung (bấm không ăn). Giữ tin phải tự đưa `preview:`, iOS tự chụp thì ra ô trống.
- **`TelegramStore`**: Kho file (Ebook, File nén, Phụ đề, App, Tất cả, Đã tải).
- Danh sách chat: lọc Kênh, Nhóm, Riêng; số chưa đọc; Kho file; Tin đã lưu; giữ chat để mở phần Phim hoặc đánh dấu đã đọc.
- Đi tới chỗ khác từ menu hoặc link: `goTelegram` (thêm vào `path` của Thư viện), không dùng `navigationDestination(item:)`.
- **Khác Android:** không vuốt để trả lời (giữ tin rồi chọn), không có thông báo tin mới (app không chạy nền), loại "APK" gọi là "App".
- **Kiểm yêu cầu TDLib trên Linux:** npm `prebuilt-tdlib@0.1008071.0` cùng bản 1.8.71; sơ đồ đúng bản ở `tdlib/td` commit 96f502d3 (`td_api.tl`). JSON sai tên khoá thì TDLib im lặng bỏ qua, nên phải so với sơ đồ.
- **Chưa kiểm:** với tài khoản thật (đăng nhập, nhắn, gửi file, tin mới tới, link t.me). Chat mẫu ở `SelfTestData.chat`.

## 22. Link chia sẻ PikPak: xem không cần lưu (23/12)
- Bấm link `mypikpak.com/s/...` ở đâu (tin Telegram, tab Trình duyệt, dán vào nút "+") cũng mở như một thư mục ở tab Thư viện: vào thư mục con, bấm phim là phát thẳng, có tập kế và phụ đề cùng thư mục. `PikPakModel.openShare` đặt `shareToOpen`, `RootView` chuyển tab, `LibraryView` thêm vào `path`.
- `Folder.share(id:parent:)`; `PlayItem.server` của phim PikPak = mã link chia sẻ, `nil` là phim trong kho. Lấy link phát qua `PikPakModel.file(for:)`. Mật khẩu link nằm ở `ShareLinks` (UserDefaults), không nằm trong lịch sử xem.
- Giữ vào mục: Lưu vào kho, Lưu rồi phát. Nút trên cùng: Lưu hết vào kho. Không tải thẳng từ link về máy (giống Android).
- **Lưu rồi phát** (`PikPakModel.copy`): chép vào "Pack From Shared", phát, đóng trình phát thì hỏi xoá. Chỉ xoá được bản có trong `ShareLinks.copies`; bản không chắc là mới chép (không nằm trong "Pack From Shared", hoặc có sẵn từ trước) thì coi là phim của Sơn, không bao giờ xoá.
- Dòng "Link chia sẻ" ở đầu kho PikPak: các link đã mở (đổi tên, sao chép, bỏ) và các bản lưu tạm (xoá hết, giữ hẳn).
- **Chưa kiểm với tài khoản thật:** mở link, link có mật khẩu, phim bị ngắt ở phút nào, Lưu rồi phát, xoá bản tạm.

## 23. Bộ nghe cho phim Nhật (23/12)
- Sơn muốn so các mô hình nghe tiếng Nhật. Bảng Phụ đề có mục "Phim Nhật nghe bằng": SenseVoice, Moonshine (72 MB), Haas-ja (660 MB). Đang xem mà bấm đổi thì nghe lại từ chỗ đang xem; mỗi bộ cất câu riêng (`HeardFilm.Kind` `ai`, `ai-moon`, `ai-haas`) nên bấm qua lại là có ngay.
- Phim lạ vẫn nghe bằng SenseVoice trước; nhận ra tiếng Nhật thì tự đổi sang bộ đã chọn (`JapaneseEar.kind`).
- **Đo trên Linux, 2 nhân, 5 câu bản tin có sẵn lời chuẩn:** SenseVoice RAM 445 MB, nhanh gấp 19 lần, sai vài chữ (4/5 câu có lỗi); Moonshine 254 MB, gấp 32 lần, sai 1 câu; Haas-ja 1154 MB, gấp 9 lần, đúng cả 5. Đây là giọng đọc rõ, KHÔNG phải tiếng phim.
- Chốt chặn thiếu RAM: `JapaneseEar.heavy` đánh dấu khi mở Haas-ja, ra nền thì bỏ dấu; mở app mà dấu còn thì về SenseVoice và báo. Đổi bộ nghe thì đóng bộ cũ xong mới mở bộ mới (`Hearer.room`).
- Moonshine theo Moonshine Community License, không thương mại (Sơn dùng riêng).
- **Đã chạy giả lập (lượt 51284201189, đạt hết):** tải đủ 5 mô hình; ba bộ đều nghe được file giọng máy tiếng Nhật, Haas-ja đúng cả 3 câu, Moonshine và SenseVoice sai vài chữ; chốt chặn thiếu RAM; ảnh bảng Phụ đề và màn Mô hình nghe đúng. **Chưa thử:** bấm đổi bộ nghe giữa phim, tự đổi khi nhận ra tiếng Nhật, và Haas-ja trên iPhone thật.

## 24. Sơn thử Bản 8 trên máy thật, hai lỗi (23/12)
- **Phim Nhật mà tiếng gốc hiện tiếng Anh.** Lúc chưa biết phim nói tiếng gì, SenseVoice nghe nhạc nền và tiếng động ra "The.". Đã dựng lại được đúng lỗi trên Linux; cùng đoạn đó khi giữ ở tiếng Nhật thì ra dấu câu hoặc một chữ kana lẻ. Sửa: bỏ chữ bịa (`SpeechText.isNoise`); chốt tiếng Nhật sau 6 câu có kana (trước là 12); **không bao giờ khoá ở tiếng Anh**, chỉ ghi nhãn; khi chốt thì nghe lại các câu đầu bằng đúng tiếng (`Hearer.Event.redone`); phim đã lưu với tiếng đoán sai thì bỏ phần cũ, nghe lại.
- Bảng Phụ đề có thêm "Phim đang nói" để tự chọn tiếng khi máy đoán sai (`HeardFilm.speak`).
- **Tải phim web đứng giữa chừng, phải tự mở lại trang.** Nay app tự làm: `Downloads/LinkFinder.swift` mở lại trang trong thẻ ẩn (câm, không mở gì ra ngoài), chờ trang đưa link, chỉ nhận link có cùng số mẩu và một mẩu giống hệt phần đã có (file thường: cùng dung lượng), không thấy thì hỏi yt-dlp. Vẫn không được thì nghỉ 30 giây thử lại link cũ với 3 kết nối, mở trang thêm một lần nữa, rồi mới báo lỗi kèm mã. Lặp lại bao nhiêu lần cũng được miễn là lần nào cũng tải thêm được.
- Giới hạn: phải để app mở. Trang bắt giải "không phải người máy" hoặc phải bấm qua quảng cáo mới ra phim thì vẫn phải tự mở trang.
- **Bài thử:** "tự mở lại trang lấy link mới" (trang giả: phiên hết hạn cả danh sách, có quảng cáo đứng trước) đạt trên cả hai loại máy, app tự mở trang 2 lần, phim đủ và đúng thứ tự. Lượt 51295360938 (máy Intel) từng hỏng bài này, lượt sau đạt mà chưa sửa phần tìm link: đoán là máy chậm, chưa chứng minh được. Hỏng lại thì đọc `LinkFinder.trace` trong lời báo của bài thử. **Chưa thử với trang phim thật.**
- Câu nói tiếng Anh thật trong phim Nhật vẫn hiện tiếng Anh, đó là đúng.
- Phiên Claude không được sửa hay xoá Releases qua API (403); ghi chú bản chỉ sinh từ tên commit, nên tên commit phải viết cho Sơn đọc hiểu, commit chỉ sửa bài thử thì đặt tên bắt đầu bằng "HANDOFF".

## 25. So các mô hình nghe theo từng tiếng (tra 23/12, chưa viết mã)
- Sơn hỏi mô hình nào nghe tốt nhất cho từng tiếng và nặng bao nhiêu. Dung lượng trên máy: Cohere Transcribe 2 Nano khoảng 480 MB (bản int4 cho sherpa-onnx do người ngoài đổi: `Sporer/sherpa-onnx-cohere-transcribe-2.0-nano-int4`); Qwen3-ASR 0.6B int8 987 MB (có sẵn ở `asr-models`); Parakeet 0.6B tải khoảng 485 MB, trên máy khoảng 670 MB; Cohere Transcribe 2 (2B) int8 khoảng 2,9 GB; Qwen3-ASR 1.7B bản gốc 4,7 GB; ChunkFormer bản gốc 615 MB; PhoWhisper-large bản gốc 6,2 GB.
- **Sarashina3.2 ASR chỉ gọi qua API, chưa thấy cho tải về**: không dùng trong máy được.
- **Đã đo Transcribe 2 Nano (24/12, máy Linux 2 nhân; mô hình chính thức `sherpa-onnx-cohere-transcribe-2.0-nano-int8` ở release `asr-models` của k2-fsa: tải 516 MB, bung ra 955 MB).** Kết luận: đáng đưa vào, chờ Sơn quyết.
  - Đề: 20 câu kiểu lời phim mỗi tiếng (giọng máy, có lời chuẩn), sạch và trộn nhạc; vài câu giọng người thật Nhật, Hàn; tiếng trong video quay màn hình của Sơn. Mẫu nhỏ, chỉ để so tương đối.
  - Câu giọng người thật, tỉ lệ sai: Nhật Nano 0%, Haas-ja 0%, Moonshine 1,2%, SenseVoice 6,1% (5 câu); Hàn Nano 0%, SenseVoice 2,6% (4 câu).
  - Chỉ có nhạc, không ai nói: Nano (đã chỉ định tiếng) không bịa chữ lần nào (0/40 ở cả 5 tiếng); Nhật: SenseVoice 2/40, Haas-ja 22/40, Moonshine 40/40; SenseVoice tiếng Anh 40/40. Nano để tự nhận tiếng thì có lần ra "Thank you." ở chỗ không có lời: phải chỉ định tiếng.
  - Trung lẫn nhạc to thì Nano thua SenseVoice (4,3% so với 1,7%). Nhiều người nói chồng nhau to ngang nhau thì bộ nào cũng hỏng; lọc nhạc nền còn làm tệ hơn.
  - *(Đã có cách khác, xem mục 26.)* **sherpa-onnx 2.0.4 KHÔNG chạy được file gốc** (kích thước bộ nhớ đệm sai, câu nào cũng trả về trống). Bản sửa có trong nhánh master, chưa phát hành (`IsV2`, `GetInputTypeInfo`). Hai cách: chờ bản sau, hoặc gọi thẳng onnxruntime có sẵn trong app. Cách tính đã chạy đúng bằng Python: log-mel 128 kiểu NeMo (preemph 0,97; cửa sổ hann 400, FFT 512, bước 160; log(x+2^-24); chuẩn hoá từng dải), lời dặn `▁ <|startofcontext|> <|startoftranscript|> <|pnc|> <|verbatim|> <|ja|>`, dừng ở token 3.
  - Mỗi đoạn tối đa khoảng 35 giây; không có Quảng Đông; không có mốc giờ từng chữ.
  - RAM cao nhất (chỉ tiếng Nhật): Nano 1,5 GB, Haas-ja 1,15 GB, SenseVoice khoảng 0,45 GB, Moonshine khoảng 0,25 GB. Tốc độ: Nano gấp 5 lần tiếng phim (chạy qua Python), Haas-ja gấp 7. Chưa đo trên iPhone.

## 26. Đọc HANDOFF bên Android (24/12 00:17, Sơn bảo tham khảo)
Bản Android `5e7c47c`, mục 15ap và 15aq.
- **Nano chạy được với sherpa-onnx 2.0.4** nhờ `tools/wrap_cohere_nano.py` (repo readerPM): bọc lại lối vào/ra của file chính thức, trọng số giữ nguyên. Đã tự bọc và chạy lại trên Linux: mã sha256 trùng với `ModelPack.NANO`, số đo gần bằng chạy thẳng onnxruntime (Nhật 2,2%/1,2% khi có nhạc, Hàn 0%/0,4%, Trung 2,2%/6,9%, Việt 0%/0,5%, Anh 0%/1,2%), không bịa chữ khi chỉ có nhạc (0/20 mỗi tiếng), RAM 1,54 GB, nhanh gấp 6. **Vậy bỏ cách "gọi thẳng onnxruntime".**
- Cách dùng: cấu hình `cohere_transcribe` (encoder, decoder, language) + `tokens`; đặt theo từng câu bằng `SherpaOnnxOfflineStreamSetOption`: `language` = mã tiếng, `use_itn` = "1"; `use_itn` = "0" nghĩa là tự nhận tiếng. Bản 2.0.4 dừng ở 6 mã/giây: số mã >= giây*6 - 1 thì nghe lại với im lặng nối sau (dài thêm một lần đoạn đó + 3 giây).
- Mã chữ của Nano có mã là nửa ký tự (tiếng Trung, Nhật): chỉ đếm `count`, đừng đổi từng mã thành chữ.
- File trên kho `asr-models` (`cohere-nano-encoder.int8.onnx.gz`, `cohere-nano-decoder.int8.onnx.gz`, `cohere-nano-tokens.txt`) **chưa có**: CI Android chỉ đưa lên ở lần dựng tới. iPhone cần có trước khi dùng.
- **Bộ dịch:** trang hạn mức Groq (xem 23/12) ghi gpt-oss-120b 10 lượt/phút, 100 lượt/ngày; app iPhone đang gọi cách nhau 2,5 giây (tính cho 30 lượt/phút), cần hơn 6 giây. `GeminiClient.thinking` gửi "minimal" cho Gemini 4 trong khi bên Android ghi Hydrogen chỉ nhận từ "low": tốn thêm một lượt gọi. Bên Android đề xuất Gemini 3.8 Flash trước bản Lite. Chờ Sơn chọn thứ tự.

## 27. Bản 10: Cohere Nano và bộ dịch (24/12, Sơn: "Hai việc trên cứ theo ý em rồi Build")
- **Bộ nghe:** bảng Phụ đề đổi mục "Phim Nhật nghe bằng" thành "Nghe phim bằng": SenseVoice, Cohere Nano, Haas-ja, Moonshine. `JapaneseEar` đổi tên thành `PickedEar`, khoá lưu vẫn là `ai.ja`. `PickedEar.best(for:)` trả về bộ đã chọn nếu nghe được tiếng đó và đã tải, không thì SenseVoice.
- Nano phải được bảo trước tiếng phim (để tự nhận thì bịa chữ), nên SenseVoice vẫn nghe trước, nhận ra Nhật, Hàn, Trung, Anh thì tự đổi. Phim nói tiếng Việt: dòng "Phim nói tiếng Việt" dùng Nano nếu đang chọn Nano, không thì Zipformer. Quảng Đông vẫn SenseVoice.
- Nói nhanh chạm trần 6 mã/giây thì nghe lại với im lặng nối sau (`SpeechEngine.hear`). Đã thử qua cổng C của 2.0.4 trên Linux.
- **Thiếu RAM:** trước khi mở mô hình nặng hỏi `os_proc_available_memory()`, thiếu thì báo chứ không mở (Nano cần 1,9 GB trống, Haas-ja 1,4 GB). Chốt chặn cũ (`PickedEar.heavy`) áp dụng cho cả hai.
- Sửa kèm: máy chậm mở mô hình nặng quá 25 giây thì trước đây app tưởng đứt tiếng, làm lại mãi (`Hearer.isWorking`, lộ ra ở lượt 51495080720 trên máy Intel); mở mô hình hỏng rồi bấm "Thử nghe lại" thì trước đây treo (luồng nghe đã chết).
- **Bộ dịch:** Gemini trước, Groq dự phòng (`Translators.firstWorking`). Thứ tự Gemini: 3.8 Flash, 4 Hydrogen, 3.6, 3, rồi các bản Lite; đoạn trên 20 câu dùng bản mạnh (20 lượt/ngày mỗi bản), đoạn ngắn dùng Lite. Mô hình quá tải nghỉ ít nhất 1 phút, mô hình khác dịch thay, tối đa đổi 2 lần mỗi đoạn. Mỗi mô hình có nhịp gọi riêng. Groq cách nhau 6,3 giây.
- **`thinkingLevel`:** trang của Google ghi 3.8 Flash và Gemini 4 chỉ có low, medium, high; gửi "minimal" là lỗi. App gửi "low" từ 3.8 trở lên. (Bản Android đã sửa ở `cb782c3`.)
- Trang hạn mức Groq ghi số này là mức gốc của gói Developer, không ghi riêng gói miễn phí; số đúng xem trong tài khoản.

## 28. So mã với handoff dịch và nghe của bên Android (24/12 11:26; đã sửa hết trong Bản 11, xem mục 29)
Nguồn: file Sơn gửi, cùng nội dung với mục 15as của repo `readerPM`. Bên đó gọi API thật một lần (24/12, 10:20–10:40), chất lượng do Claude chấm: tin vừa phải.

**Kết quả thử thật** (lượt/phút, lượt/ngày; ngày tính theo giờ Los Angeles)
| Mô hình | Hạn mức | thinkingLevel | Kết quả |
|---|---|---|---|
| 4 Hydrogen | 5 / 20 | low | tự nhiên nhất, 2–9 s |
| 3 Flash | 5 / 20 | minimal | tốt, 2–5 s |
| Helium (`gemini-helium`) | 5 / 20 | minimal | hay ngang Hydrogen, hay quá tải |
| 3.8 Flash | 5 / 20 | low | tốt, quá tải nặng (9–155 s) |
| 3.1 Flash Lite | 15 / 500 | minimal | tốt, thường 2–5 s |
| 3.5 Flash Lite | 15 / 500 | minimal | được, đôi lúc dính chữ |
| Gemma 4 31B (`gemma-4-31b-it`) | 30 / 14.400, 16.000 token/phút | minimal | dịch tốt, gần như luôn quá tải, 31–50 s |
| Gemma 4 26B (`gemma-4-26b-a4b-it`) | như trên | minimal | khá, có lúc trả danh sách rỗng, 13–59 s |
| 3.6 Flash | 5 / 20 | minimal | kém nhất, chậm |

**Cần sửa trong `GeminiClient` / `Translators`**
1. **Lỗi nặng nhất, có trong Bản 10:** mô hình không trả lời thì chờ tới 90 giây rồi ném `URLError`. `translate` và `firstWorking` chỉ bắt `TranslateError`, nên vòng dịch gọi lại đúng mô hình đó, không đổi. Bản 10 lại đặt 3.8 Flash (hay quá tải) lên đầu. Sửa: quá 40 s (Gemma 90 s) thì bỏ, nghỉ 10 phút, chuyển mô hình.
2. Thứ tự đoạn dài: 4 Hydrogen → 3 Flash → Helium → 3.8 Flash → 3.1 Lite → 3.5 Lite → Gemma 31B → Gemma 26B → 3.6 Flash. Đoạn ngắn: 3.1 Lite → 3.5 Lite → các bản 20 lượt → Gemma. Bỏ 2.5 Flash Lite.
3. Thêm Helium và Gemma: `core()` chỉ nhận tên bắt đầu bằng "gemini"; `thinking()` chỉ nhận tên có số nên Helium và Gemma chạy mức mặc định; Gemma cần giữ nhịp 16.000 token/phút (bên Android tính 14.000).
4. Danh sách mô hình đã lưu không có số phiên bản: thêm mô hình mới mà không hỏi lại Google thì không dùng được. Thêm số phiên bản như `PLAN_V`.
5. Lỗi 5xx: đang nghỉ 60 s và vẫn trừ lượt; cần nghỉ 5 phút, không trừ lượt.
6. Trả thiếu quá nửa số câu: đang nhận luôn (hỏi lại 3 lần rồi để tiếng gốc); cần đưa mô hình khác. Trả rỗng hoàn toàn thì đã đổi rồi.
7. Đang đổi tối đa 2 lần mỗi đoạn; cần 4. Lỗi 400 nhắc `schema`: chưa xử lý, mới xử lý `thinking`.
8. Groq: file ghi Sơn muốn Groq là một lựa chọn, chỉ tự chuyển khi bộ đang chọn hết lượt ngày hoặc khoá bị từ chối. App hiện chuyển sang Groq cả khi Gemini chỉ trục trặc tạm, dễ hết 100 lượt/ngày.

**Đã giống, không phải sửa:** lời dặn, schema, `temperature` 0.15, 50 câu kèm 6 câu trước, bỏ phần `thought`, nhặt JSON bị cắt, 429 theo ngày và theo phút, `low` cho 3.8 Flash và 4 Hydrogen, Groq cách 6,3 s với gpt-oss-120b, khoá trong Keychain; Nano: file bọc và sha256, `use_itn`, chạm trần 6 mã/giây.

**Khác có chủ ý:** app dùng bản mạnh khi đoạn TRÊN 20 câu (file ghi từ 20), vì đoạn đang cần gấp của app dài đúng 20 câu và nên đi Lite cho nhanh. Không cần đoán tiếng theo chữ viết cho Nano vì SenseVoice nhận tiếng trước.

**Câu hỏi chờ Sơn:** (a) sửa mục 1–7; (b) Groq thành lựa chọn như mục 8; (c) khi chọn Nano, phim Trung vẫn để SenseVoice (đo 24/12 lúc có nhạc to: SenseVoice sai 1,7%, Nano 4,3%). File khuyên Nhật dùng Haas-ja, nhưng em đo thì Nano không bịa chữ trên nhạc (0/40) còn Haas-ja 22/40: để Sơn thử trên phim thật rồi chốt.

## 29. Bản 11: bộ dịch theo kết quả gọi thật (24/12)
Sơn đồng ý cả ba câu hỏi ở mục 28.
- **`GeminiClient`:** chín mô hình đúng thứ tự mục 28 (`plan`, `planVersion` = 2: khoá đã lưu tự hỏi lại danh sách một lần, thêm mô hình thì tăng số này). Chờ tối đa 40 giây, Gemma 90 giây (`TranslateFormat.data(for:within:)`), quá thì nghỉ 10 phút và đổi mô hình. Lỗi 5xx nghỉ 5 phút, không trừ lượt. Thiếu quá nửa số câu hoặc không chịu dịch thì nghỉ 10 phút, đổi; đổi tối đa 4 lần, hết thì trả bản thiếu nếu có. Lỗi nhắc `thinking` hoặc `schema` thì bỏ đúng phần đó. Gemma giữ 14.000 token/phút.
- **Đoạn bị mô hình từ chối** (`TranslateError.refused`): trước đây vòng dịch hỏi lại mãi một chỗ. Nay gửi nhóm 10 câu, vẫn không chịu thì để tiếng gốc cho nhóm đó rồi dịch tiếp phần sau. Phần này app iPhone tự thêm, bên Android chưa có.
- **Cài đặt › Dịch phụ đề › Dịch bằng:** Gemini (mặc định) hoặc Groq (`Translators.preferred`, khoá `translate.engine`). Chỉ sang bộ kia khi hết lượt ngày hoặc hỏng khoá.
- **Phim Trung:** chọn Nano thì vẫn nghe bằng SenseVoice (`Kind.hears`).
- Bài thử "bộ dịch gặp mô hình hỏng" dùng máy chủ Google giả: một mô hình im lặng, một lỗi 503, một trả thiếu câu, một hết lượt ngày. **Chưa gọi API thật từ app iPhone.**

## 30. Đối chiếu ba bản reader (24/12 15:14, Sơn gửi bảng so Android, iOS, PlayerM)
Đã dò lại các dòng nói về iOS trong mã: đúng cả. Sáu lỗi trong bảng iOS đều đã sửa, không phải bù gì.

**iOS còn thiếu, theo thứ tự đề xuất**
1. Chỉnh phụ đề sớm, muộn: chưa có. Phụ đề do app vẽ thì dời giờ trong `SubtitleModel`; phụ đề có sẵn trong phim thì phải chỉnh qua VLC. Có ích nhất với file SubtitleCat.
2. Cỡ chữ và vị trí: `SubtitleOverlay` đang cố định 18/22 điểm, cách đáy 14.
3. Hết phim tự sang tập kế: `PlayerModel` lúc `.ended` thì đóng, `playNext()` đã có sẵn. Chờ Sơn chọn: tự sang luôn, hay đếm ngược và có nút huỷ.
4. Bảng tên riêng khi dịch: gửi kèm trong lời dặn của `TranslateFormat`. Chờ Sơn chọn lưu theo thư mục phim hay dùng chung.
5. Phụ đề có sẵn của trang web: `CaptureScript` chưa bắt file .vtt/.srt hay `textTracks`. Việc lớn hơn, để sau.
- Mục 1 tới 4 đã làm trong Bản 12, xem mục 32.
- Chưa cần: chọn Qwen cho Groq (đã có 9 mô hình Gemini), vạch chương, lặp A–B, bỏ qua mở đầu, danh sách câu.

## 31. Chặn quảng cáo ngang bản Android (24/12, Sơn 23:01: "Gắn repo và viết đi")
**Vì sao:** Sơn thử Bản 11, một trang vẫn hiện khung quảng cáo; quảng cáo dính đáy thì bị khung nút "Chọn phần tử để ẩn" nằm đè lên, không chạm được. Đọc mã Android (`assets/rpm/adblock.js`, `WebAdBlock.java`) thì iOS thiếu: tự nhận biết banner, luật ẩn nâng cao, scriptlet, ba danh sách uBlock.

**Đã viết:**
1. **Khung chọn phần tử** (`PickerScript`): thấy có thứ dính đáy thì khung nút tự lên đầu trang; đang đè lên khối vừa chọn cũng tránh; nút "↑ Lên / ↓ Xuống" đổi chỗ bằng tay (đã bấm thì thôi tự nhảy). Có tấm trong suốt hứng chạm nên chọn được cả khung nhúng của máy chủ khác (bản cũ và Android chạm vào đó là rơi vào khung). Chạy trong thế giới riêng `rpm-ads`, trang không giả tin được.
2. **Tự nhận biết banner** (`AdPageScript`, từ phần 7 của `adblock.js`): theo tên khối, khung nổi, dáng banner, nơi link dẫn tới, chữ nhà cái. Công tắc chung "Tự nhận biết banner quảng cáo" (bật sẵn, `adblock.banners`) và "Tự ẩn banner trên <trang>" (`adblock.banners.off`) trong bảng Chặn quảng cáo; bảng ghi số banner đã ẩn. Trang mà bộ lọc ghi `$generichide` thì không chạy.
   - Chặt hơn Android để khỏi ẩn nhầm: tên như `downloads-top`, `popup-add` không tính; khối mang tên quảng cáo mà bọc trình phát, menu, tiêu đề, nhiều chữ hay nhiều link thì giữ; đầu trang, menu, ô tìm không bao giờ ẩn cả khối.
   - Mạnh hơn Android: khung nhúng của máy chủ khác đúng cỡ quảng cáo (300×250, 320×50…) thì ẩn, trừ trình phát, mã xác nhận, bản đồ, nhạc, đăng nhập, thanh toán (`USEFUL`).
3. **Luật uBlock nâng cao** (`PageRules`): `:has-text`, `:upward`, `:xpath`, `:matches-css/attr/path`, `:min-text-length`, `:remove`, `:remove-attr/class`, `:style`; luật cho `trang.*`; luật ẩn cho khung nhúng (WebKit chỉ xét tên trang chính nên trước đây luật của khung trình phát không chạy).
4. **Scriptlet** (`Scriptlets`): tự viết 30 đoạn theo tài liệu của uBlock, không chép mã. Phủ khoảng 2.800/3.050 lời gọi trong các danh sách đang bật. **Không làm:** nhóm `trusted-…` và vài đoạn hiếm.
5. **Danh sách:** thêm uBlock sửa trang lỗi, sửa nhanh, trang độc hại (bật sẵn, máy cũ tự bật). Lần đầu mở bản mới, app tải lại bộ lọc một lần.

**Cách gắn:** script đầu trang của iPhone không hỏi lại app kịp, nên `BrowserTab.applyScripts` gắn lại script theo máy chủ lúc trang sắp mở (`decidePolicyFor`), khung nhúng thì `addScripts` ngay trước khi khung tải. Luật cất ở Application Support/`adblock-page.txt`. `AdBlocker.restore()` chạy trước khi mở lại thẻ cũ, để trang đầu tiên không lọt quảng cáo.

**iPhone không làm được như Android:** xem từng yêu cầu mạng (nên không đếm được số mục chặn, không thay bằng file giả `$redirect`), quy tắc mạng viết bằng regex, `$csp`, `$removeparam`.

**Đã thử:** trên WebKit thật của iPhone giả lập (lượt 51628739542): bộ lọc 77.743 quy tắc, từ chối 0; 12.406 nhóm quy tắc ẩn đều hợp lệ (trước đó luật `:has` lồng nhau làm mất cả nhóm 40 quy tắc mà không báo); trang mẫu giữ đủ menu, bìa phim, trình phát, ẩn hết quảng cáo; luật và scriptlet chạy cả trong khung nhúng; trang cấm `<style>` vẫn ẩn được; khung chọn phần tử: tự tránh đáy, đổi chỗ, ẩn khung nhúng, tải lại vẫn ẩn, hoàn tác. Thử nhanh không cần Mac: `research/chan-quang-cao/thu.js`. **Chưa thử:** trang thật Sơn gặp lỗi, iPhone thật, trang nào bị ẩn nhầm.

**Chưa làm, chờ Sơn chọn:** cả Android lẫn iOS đều bỏ qua dòng `!#include` trong danh sách uBlock, nên thiếu khoảng 30.000 dòng luật (`filters-general`, `filters-mobile`, `filters-2020` tới `filters-2026`). Thêm vào thì chặn mạnh hơn, bộ lọc nặng hơn, lần đầu nạp lâu hơn.

## 32. Bốn phần xem phim cho Bản 12 (24/12, Sơn 23:32: "Làm luôn chỉnh phụ đề cỡ chữ tập kế và bảng tên riêng ở bản này luôn")
Sơn không chọn hai câu hỏi ở mục 30 nên làm theo đề xuất: đếm ngược 10 giây có nút Huỷ, bảng tên lưu theo thư mục phim.
1. **Chữ sớm hay muộn** (`SubtitleOffset`, bảng Phụ đề): nấc 0,1 và 0,5 giây, giữ tay thì chạy liên tục, tối đa 10 phút. Nhớ theo phim + phụ đề đang bật (`subtitle.offsets`, 200 mục). Phụ đề app vẽ (file rời, AI): `SubtitleModel.offset`, `position` là giờ đã trừ phần lệch. Phụ đề trong phim: `currentVideoSubTitleDelay` của VLC (micro giây).
2. **Cỡ chữ, vị trí** (`SubtitleStyle`, dùng chung mọi phim): 60–240%, cao tới 80% màn hình; đang chỉnh mà phim không có câu nào thì hiện "Chữ phụ đề mẫu". Phụ đề trong phim: VLC 3 chỉ nhận lúc mở (`--sub-text-scale`, `--sub-margin`), nên chỉnh xong 1,5 giây thì `PlayerModel.restyleInside` mở lại phim đúng chỗ, chọn lại đúng rãnh. Phụ đề dạng ảnh có thể không đổi cỡ.
3. **Tập kế** (`PlayerModel.finished`, `upNext`): hết phim thì đếm 10 giây, "Huỷ" là đứng lại, "Xem luôn" là sang ngay. Rời app giữa lúc đếm cũng dừng đếm. Tập cuối, phim web, Telegram thì đóng như cũ. Công tắc: Cài đặt → Xem phim (`player.autonext`, bật sẵn).
4. **Bảng tên riêng** (`NameList`, mở từ bảng Phụ đề khi đang bật dịch): mỗi thư mục phim một bảng (Application Support/`ten-rieng`), phim web dùng chung một bảng, Telegram theo cuộc trò chuyện. Gửi kèm lời dặn (`TranslateFormat.system(fixed:)`) cho cả Gemini và Groq; quá 40 tên thì chỉ gửi tên có mặt trong đoạn đang dịch. Sửa bảng thì chỉ dịch lại những câu có tên vừa đổi.

**Đã thử trên giả lập (lượt 51636098142, 51628739542):** sớm muộn đúng với file rời, nhớ riêng từng phim; độ lệch vào tới VLC; phụ đề trong phim to gấp đôi và nhấc 40% đúng chỗ, mở lại đúng rãnh; đếm ngược 10,4 giây rồi sang tập 2, Huỷ thì đứng, tập cuối thì đóng; bảng tên dùng chung cho cả thư mục và nằm trong lời dặn. **Chưa thử:** bảng tên với khoá Gemini, Groq thật; phụ đề dạng ảnh; NAS và PikPak khi mở lại phim để đổi cỡ chữ.
- Bài thử mới cần `research/tieng/phu-de.mkv`: mỗi giây một câu, vì VLC không hiện câu đã bắt đầu trước lúc chọn rãnh.

## 33. Trình duyệt vào mạng thất thường (26/12, Sơn 12:00: "đối chiếu với bên readerPM của android... kiểm tra thêm check log xem vấn đề nằm ở đâu")
Đọc mã hai bên (Android nhánh `dev`), **chưa có log từ máy Sơn. Đã sửa ở mục 34**; bảng dưới là Bản 12. Kiểu tách gói, chỗ cắt tên trang, danh sách DNS hai bên giống nhau. Khác ở cách chịu lỗi:

| Việc | Android | iPhone (Bản 12) |
|---|---|---|
| Trang bị nhà mạng chặn DNS | Nhớ trang đó vào máy, lần sau đi thẳng DNS AdGuard; AdGuard hỏng thì hỏi Cloudflare | Không nhớ: kết nối nào cũng thử DNS nhà mạng trước (chờ tới 9 giây), rồi mới hỏi Cloudflare, không có DNS thứ ba |
| Đổi Wi-Fi và 4G | Đường nối im 5 phút thì đóng; Chromium tự bỏ kết nối cũ khi đổi mạng (hiểu biết chung, chưa thử) | Không theo dõi đổi mạng, không đóng đường nối cũ |
| Proxy trong máy hỏng | Có `addDirect`: vẫn đi thẳng được | `allowFailover = false`: mọi trang lỗi tới khi cổng mở lại |
| Nhật ký | Có cho phần tải (`DlLog`), chưa có cho trình duyệt | Không có |

**Bốn chỗ yếu, xếp theo mức nghi:**
1. **DNS cứu hộ** (`WebTunnel.ways`, `find`): không nhớ như bảng trên. Lỗi chắc chắn: `SecureDNS.ask` chờ 8 giây, mà `TunnelLine.connect` chờ mỗi địa chỉ 9 giây, nên khi 1.1.1.1 im lặng thì 1.0.0.1 không bao giờ tới lượt. DNS không tới được cũng không nhớ, tên miền sau lại chờ 8 giây.
2. **Đường nối chết khi đổi mạng hoặc app ngủ dậy** (`TunnelLine`): WebKit chỉ thấy kết nối tới 127.0.0.1, vốn không đổi, nên có thể dùng lại đường đã chết và trang quay mãi. Phần mã thiếu là chắc chắn; hậu quả là suy luận. Lúc mạng vừa đổi, `.waiting` bị coi là hỏng ngay nên trả 502 trong tích tắc.
3. **Cổng proxy sau khi app ngủ** (`LocalPort.listen`): iOS thu cổng thì mở lại đúng cổng cũ. Diễn đàn Apple 129452: trên máy thật mở lại cổng cũ có thể báo "Address already in use" dù bật `allowLocalEndpointReuse`, giả lập thì không bị (thread nói về iOS 13, cổng UDP). Thử 6 lần không được thì cổng chết tới lần quay lại app sau; hoặc `apply()` gỡ proxy, trang đi thẳng không tách gói. Bài thử giả lập không bắt được loại này.
4. **Bị cắt sau gói đầu (RST)** (`TunnelLine.sendAll`): đóng luôn, không thử kiểu tách khác hay DNS khác. Android cũng vậy.

**Chặn quảng cáo của Bản 12:** script và quy tắc không đụng tới đường nối, không thấy chỗ làm mất mạng. Có thể làm hỏng một trang cụ thể; chưa loại trừ với trang của Sơn. Lần đầu mở trình duyệt phải nạp luật trước, trên giả lập khoảng nửa giây.

**Đề xuất sửa (chờ Sơn):** (a) nhớ trang bị chặn như Android, hỏi AdGuard rồi Cloudflare, sửa thời gian chờ; (b) `NWPathMonitor` + quay lại app thì đóng đường nối cũ, chờ mạng lên một chút thay vì báo lỗi ngay; (c) cổng cũ không mở được thì lấy cổng mới và trỏ lại trình duyệt; (d) bị cắt trước byte trả lời đầu tiên thì tự nối lại với kiểu tách khác, DNS khác, trang không hay biết; (e) **Nhật ký mạng** ở Cài đặt → Duyệt web → Mạng và DNS, nút "Sao chép nhật ký": giờ, tên máy chủ, cách hỏi DNS, thời gian nối, lý do hỏng, lúc đổi mạng, lúc mở lại cổng. Không ghi đường dẫn trang, cookie, nội dung; chỉ giữ trên máy.

**Thử được ngay trên Bản 12, không cần dựng:** chọn DNS AdGuard cho trình duyệt (né chỗ 1); lúc trang không vào thì tắt hẳn app mở lại, vào được ngay thì nghi chỗ 2 hoặc 3.

## 34. Sửa mạng của trình duyệt và nhật ký mạng (26/12, Sơn 12:06: "Sửa đi"; có trong Bản 13)
**File:** `Net/WebTunnel.swift` (cài đặt, cổng, mạng đổi, thứ tự thử), `Net/TunnelLine.swift` (một kết nối, tách khỏi WebTunnel), `Net/RouteMemory.swift` (trang nào nhớ đường nào), `Net/LocalPort.swift` (viết lại), `Net/NetLog.swift`, `Settings/NetworkSettings.swift` (`NetLogScreen`), `Browser/BrowserTab.swift` (`recover`).

1. **Tự đổi đường và nhớ.** `attempts(for:)`: DNS đang chọn → AdGuard → Cloudflare (→ Google nếu trùng), rồi tới tách kiểu `many`, `tcp`. Gói chào TLS được giữ lại: máy chủ chưa trả byte nào mà bị cắt, im 10 giây, hoặc chê gói chào (byte 0x15) thì thử lần sau trên cùng kết nối của trình duyệt. Vào được bằng cách nào thì nhớ theo tên miền gốc 14 ngày (`net.routes`); đổi cài đặt mạng hoặc xoá lịch sử thì quên. Cùng địa chỉ + cùng kiểu tách thì không thử lại. DNS hỏi không được thì đứng cuối hàng 60 giây. Địa chỉ của máy chủ DNS chờ 3 giây mỗi cái (trước là 9, lâu hơn cả lượt hỏi 8 giây).
2. **Trang trả chứng chỉ sai** khi đang dùng DNS của máy: coi là địa chỉ giả, nhớ hỏi AdGuard rồi tải lại một lần (`distrust`). Không bao giờ bỏ qua lỗi chứng chỉ.
3. **Kết nối cũ:** `NWPathMonitor` thấy đổi mạng thì đóng kết nối im từ 3 giây; rời app quá 20 giây rồi quay lại thì đóng kết nối im từ 20 giây; im 5 phút thì đóng (như Android); `connectionDropTime` 15 giây; mất đường mạng 4 giây thì đóng. Đang mất mạng thì chờ mạng lên chứ không báo lỗi ngay.
4. **Cổng trong máy:** mỗi lần quay lại app thì tự nối vào thử; chết thì mở lại, cổng cũ không mở được thì lấy cổng khác và trỏ lại trình duyệt. Hai nơi cùng gọi `apply()` thì chung một lượt mở (trước đây lượt gọi đầu bị bỏ rơi 3 giây rồi gỡ proxy).
5. **Trang hỏng vì đường nối** thì tự tải lại đúng một lần (chỉ lượt mở thường, không phải gửi biểu mẫu, lùi, tiến). Lời báo lỗi có thêm mã.
6. **Nhật ký** (`Application Support/nhat-ky-mang.txt`, tối đa 400 KB, chép ra 100 KB cuối): `#số máy-chủ cách-hỏi-DNS địa-chỉ · nối, trả lời ms · trước đó: ...`, dòng `HỎNG`, `ĐỔI MẠNG`, `rời app`, `TRANG`. Chỉ tên máy chủ, không đường dẫn. Tắt được; xoá lịch sử thì xoá luôn.

**Bài thử:** nhóm "mạng:" trong `SelfTest` (máy giả cắt kết nối, máy giả im lặng, địa chỉ không tới được, cổng bị chiếm, trang tự tải lại, dọn kết nối, nhật ký không lộ đường dẫn). Đạt cả 8 bài ở lượt 51905112312 (chip Apple), kèm xem và tải phim web, tự lấy link mới, Telegram, qBittorrent; lượt 51902699129 đạt thêm chặn quảng cáo, yt-dlp, tải nhiều khúc.
- **Bẫy đã gặp:** trong `LocalPort.bind`, khối `fail` giữ chặt `NWListener`; để nó trong `stateUpdateHandler` sau khi cổng đã mở thì cổng không bao giờ đóng, máy chủ đã bỏ vẫn nhận kết nối mà không trả lời, tải phim treo 40 giây mỗi lần (bài "HLS đứt giữa chừng" bắt được). Nay thay khối ngay khi cổng mở.

**Giả lập không thử được:** đổi Wi-Fi sang 4G thật, app ngủ thật, bộ lọc của nhà mạng thật. Phải chờ Sơn thử và nhật ký từ máy Sơn.

## 35. So mục Cài đặt với Android (26/12, Sơn 13:09: "có làm giống như bên bản android đc không, thấy ko đc chi tiết như android")
So `SettingsActivity.java` (nhánh `dev`, `35e4c31`) với `SettingsView.swift`. **Chưa viết mã.**

**Khác về cách trình bày:** Android mỗi dòng có icon, tên, và một câu ghi đang chọn gì, để làm gì; thẻ phiên bản ở trên cùng; Chặn quảng cáo, Phụ đề là trang con. iPhone đa số dòng chỉ có tên. Chặn quảng cáo của iPhone đủ mục nhưng chỉ mở được từ nút khiên trong trình duyệt, không có trong Cài đặt.

**Nhóm 1, trình bày (làm được hết):** icon, câu mô tả và trạng thái cho mọi dòng; thẻ phiên bản; đưa Chặn quảng cáo vào Cài đặt → Duyệt web (cần `BrowserModel` dùng chung, nay nằm trong `BrowserView`); gom phụ đề AI, dịch, mô hình thành trang Phụ đề.

**Nhóm 2, mục nhỏ còn thiếu (làm được):**
- Duyệt web: tìm bằng DuckDuckGo; công tắc chặn cửa sổ bật lên (có ở nút khiên); "Dùng DNS này cho mọi trang" hay chỉ trang bị chặn; số trang đang đi vòng và nút xoá (`RouteMemory.count`, `clear` đã có); danh sách tên miền DNS AdGuard; phiên bản WebKit.
- Tải về: số luồng mỗi file (đang cố định 6), số file cùng lúc (`DownloadManager.limit`), tắt lời hỏi khi trang đưa file.
- Xem phim: mức bộ đệm (`caching` cố định 3000 ms).
- Dịch: nút Thử khoá, lượt gọi hôm nay (đã đếm trong `GeminiClient.usage`, chưa hiện), chọn mô hình Groq.
- Phụ đề AI: công tắc nghe trước phim web.
- Thông tin phim: tắt hẳn việc tra và dịch; tên miền JavBus; danh sách phim không tìm thấy.
- Riêng tư: giấu "Tiếp tục xem".
- Ứng dụng: Giới thiệu, kiểm tra bản mới (hỏi Releases rồi mở trang tải), log lỗi gần nhất.

**Nhóm 3, việc lớn (làm được, tốn công):** chế độ Sáng / Theo máy và ba bộ màu kèm icon (`Palette` đang là hằng số, dùng ở hơn 480 chỗ); độ trong của kính, giao diện Fragma; xuất, nhập file đăng nhập `.pkcred`; quét cả PikPak; chọn thư mục tải; giới hạn bộ nhớ tạm; TorBox (iPhone chưa có chức năng này).

**iPhone không làm được như Android:** cho chạy nền lâu (rời app khoảng nửa phút là iOS dừng tải); báo PikPak, qBittorrent tải xong đúng giờ khi app đóng; tự cài bản mới trong app; ExoPlayer; cửa sổ nhỏ cho mọi loại phim (chỉ MP4, MOV, HLS). Torrent và dịch trên máy: Sơn đã bỏ (mục 16).

## 36. Mục Cài đặt nhóm 1 và 2 (26/12, Sơn 13:19: "Làm nhóm 1 và 2"; có trong Bản 13)
**File mới trong `Sources/Settings/`:** `Options` (khoá UserDefaults và giá trị có sẵn, phần chạy đọc ở đây), `SettingsRows` (`SettingsPage`, `SettingsGroup`, `SettingLink`, `SettingToggle`, `SettingButton`, `SettingChoice`), `SubtitleSettings` (trang Phụ đề, trang Dịch phụ đề), `About` (thẻ phiên bản, hỏi bản mới, Giới thiệu), `CrashLog` + `crashlog.c`. `SettingsView` viết lại; `BrowserModel` nay nằm ở `RootView`, đưa xuống qua environment; `BlockerScreen(browser:tab:)` dùng chung cho nút khiên (`tab` có) và Cài đặt (`tab` nil).

| Mục | Khoá | Có sẵn | Ghi chú |
|---|---|---|---|
| Bộ đệm khi xem | `player.buffer` 0/1/2 | 3 giây | 3, 20, 60 giây như Android; chỉ VLC |
| Số luồng mỗi file | `dl.connections` | 6 | 1, 2, 4, 6, 8. Phần tự lấy link mới giảm còn tối đa 3 |
| Tải cùng lúc | `dl.parallel` | 2 | 1 đến 4 |
| Hỏi khi trang đưa file | `dl.askWeb` | bật | |
| Tìm bằng DuckDuckGo | `web.duck` | tắt | cả gợi ý khi gõ |
| Dùng DNS cho mọi trang | `net.everywhere` | bật | tắt: DNS của máy trước, DNS đã chọn sau |
| Danh sách DNS AdGuard | `adblock.picked` | tắt | 208.719 quy tắc, nạp 18 giây trên máy giả lập |
| Mô hình Groq | `groq.model` | gpt-oss-120b | hoặc qwen3.8-27b (`reasoning_effort` none) |
| Nghe trước phim web | `ai.webAhead` | bật | tắt: chỉ nghe trước 2 phút |
| Tra thông tin phim, dịch, tên miền JavBus | `movies.lookUp`, `movies.translate`, `movies.javbus` | bật, bật, gốc | |
| Phim không tìm thấy | file `movies/khong-co.list` | | mỗi mã tra lại sau một ngày |
| Giấu phim xem dở | `privacy.recent` | tắt | chỉ giấu thẻ |

- **Hỏi bản mới** chỉ chạy khi bấm: đọc `releases/latest` của repo, so `ban-N` với CFBundleVersion, rồi mở trang Releases bằng Safari. Không tự cài (Sơn đã bỏ).
- **Log lỗi:** `crashlog.c` bắt SIGABRT, SIGILL, SIGTRAP, SIGSEGV, SIGBUS, SIGFPE, ghi thẳng vào `Application Support/loi-gan-nhat.txt`; lỗi Objective-C có thêm lời giải thích; MetricKit bổ sung ở lần mở sau. Bài thử `--vang`, `--vang-objc` cố ý làm app văng, màn hình hiện đúng cả hai.
- **Bài thử:** nhóm "cài đặt:"; ảnh chụp `--screen phu-de|dich|chan|gioi-thieu|tai-khoan|khong-co|loi`, `-tab 3 -cuon web|phim|app`.
- **Chưa thử được:** khoá Groq thật với Qwen, phim VLC trên mạng yếu với bộ đệm 20 và 60 giây.

## 37. Video lỗi mạng của Sơn (26/12 13:33, Bản 12, 19 giây; chỉ xem ảnh tách ra)
**Thấy gì:** google.com báo "Chưa mở được trang. Không có mạng hoặc máy chủ không trả lời". Bấm Tải lại vài lần trên Wi-Fi: trắng rồi hỏng lại sau chừng 0,2 giây. Tắt Wi-Fi, sang 5G Viettel: lần đầu khoảng 1 giây, lần sau 0,2 giây, vẫn hỏng. DNS đang là AdGuard, tách gói `both`, Tự vượt chặn bật. Vào Mạng và DNS chọn Cloudflare, quay ra thì Cài đặt vẫn ghi AdGuard, mở lại trang cũng thấy AdGuard; làm hai lần đều vậy.

**Lỗi chắc chắn:** `NavigationLink` dựng sẵn trang con lúc trang mẹ hiện, `@State setting = WebTunnel.shared.setting` nên giữ bản chép cũ. Theo mã thì lựa chọn mới vẫn được lưu và dùng, chỉ màn hình hiện sai, và gạt thêm mục khác ở lần mở sau thì ghi đè lại DNS cũ. Đã sửa: `NetChoice` (`@Observable`) là chỗ duy nhất giữ cài đặt mạng cho màn hình. **Quy tắc:** trang con không khởi tạo `@State` từ kho không quan sát được; đọc trong `onAppear`.

**Vì sao trang hỏng (suy ra, Bản 12 không có log nên chưa chắc cái nào):** hỏng quá nhanh nên không phải chờ hết giờ. Ba khả năng: (a) cổng trong máy đã chết mà app tưởng còn mở; (b) nhà mạng cắt cả hai DNS ngoài; (c) kết nối bị cắt ngay sau gói đầu. Mục 34 đã chữa (a) và phần lớn (c). Bổ sung:
- (b), (c) `lastResort`: mọi đường vòng đều hỏng, hoặc đã thử quá 25 giây, thì đi đúng như Safari: DNS của máy, gửi nguyên gói. Chỉ khi Tự vượt chặn bật; DNS đã chọn cố ý chặn trang thì không đi.
- (c) trước đó có thêm một lần gửi nguyên gói qua DNS dự phòng, phòng khi chính cách tách bị cắt.
- (a) trình duyệt không tới được cổng (`served` không tăng) thì tải lại tối đa ba lần: đưa lại cổng, mở cổng mới (`rescueBrowser`), rồi đi thẳng. Android cũng cho đi thẳng khi proxy hỏng (`addDirect`).
- Tải lại sau khi hỏng thì mở đúng trang vừa hỏng (`aim`), trước đây WebKit có thể tải lại trang đứng trước.
- Trang lỗi có nút "Sao chép nhật ký mạng".

**Khi Sơn có Bản 13:** nếu vẫn hỏng, nhờ bấm nút đó rồi dán gửi; dòng `HỎNG` cho biết là (a), (b) hay (c).

**Sơn báo thêm 26/12 13:59:** đổi tách gói và DNS phải vài lần mới lưu; cùng lúc đó Safari vào được; hỏi phần duyệt web đã thay đổi gì từ trước tới nay. Đã xem lại toàn bộ lịch sử git:

| Bản | Thay đổi ở phần duyệt web | Ảnh hưởng tới việc vào mạng |
|---|---|---|
| 3, 4 | trình duyệt đầu tiên, tải về, bắt video | đi thẳng như Safari, chưa có đường riêng |
| **5** | **Mạng và DNS: cổng trong máy, tách gói, DNS riêng, tự vượt chặn; tách gói bật sẵn cho mọi người** | **mọi trang đi qua đường riêng này. Lỗi mạng và lỗi hiện lại lựa chọn cũ đều có từ đây** |
| 6 | chọn phần tử để ẩn, điều khiển phim của trang, cửa sổ nhỏ | không đụng tới mạng |
| 7, 8, 9 | tự lấy link mới, link PikPak mở ngay trong app | không đụng tới mạng |
| 10, 11 | chỉ sửa máy chủ thử cho bài kiểm tra | không |
| 12 | chặn quảng cáo mới, nạp luật trước khi mở trang | không đổi đường mạng; trang bị luật chặn thì báo câu khác |

`WebTunnel`, `LocalPort`, `NetworkSettings` giống hệt nhau từng byte từ `670c981` (22/12 21:36) tới Bản 12. Safari vào được còn app thì không, khớp với việc lỗi nằm ở đường riêng.

**Cách dùng tạm với Bản 12:** vào Mạng và DNS, trong một lần mở: tắt Tách gói, chọn DNS của máy, tắt Tự vượt chặn; tắt hẳn app rồi mở lại. Tắt cả ba thì proxy bị gỡ (`isOn` = false), trình duyệt đi thẳng như Safari.

## 38. Kiểm mọi đường nối của trình duyệt (26/12, Sơn 14:23: "kiểm tra cái kết nối của trình duyệt luôn nhé")
**Bài thử mới:** nhóm "kết nối:" trong `SelfTest` mở bốn trang thật (google.com, example.com, vnexpress.net, wikipedia.org) bằng WebKit, mỗi trang một kho riêng để chắc chắn là kết nối mới, rồi soi nhật ký xem có đi đúng DNS đã chọn. `UITests/SettingsTests` bấm như người dùng: chọn DNS, quay ra, mở lại, tắt tách gói, tắt app mở lại; chạy bằng `bai=bam-cai-dat`.

**Ba lỗi tìm thêm được và đã sửa:**
1. Kết nối giữ sẵn tới máy chủ DNS chết giữa chừng thì câu hỏi hỏng ngay và trang báo lỗi ngay (hỏi bằng POST nên iOS không tự gửi lại). Nay hỏng trong 3 giây thì mở kết nối mới hỏi lại. Đây là một khả năng nữa cho kiểu "hỏng sau 0,2 giây" trong video của Sơn.
2. **App văng** khi đổi DNS, tách gói lúc đang có việc mạng: `finishTasksAndInvalidate` huỷ `URLSession` mà nơi khác còn cầm. Bản 12 cũng có lỗi này ở `change()`. Nay chỉ bỏ tham chiếu, không huỷ. **Đừng thêm lại lệnh huỷ vào `WebTunnel`.**
3. WebKit giữ kết nối cũ sau khi đổi proxy, nên đổi cài đặt xong trang có thể vẫn đi đường cũ. App không ép được; đã thêm lời nhắc ở màn Mạng và DNS.

**Kết quả (lượt 51922390164 và 51925997479, chip Apple, sau khi sửa):** đạt đi thẳng; 4 kiểu tách gói; 7 DNS (AdGuard, AdGuard không lọc, Cloudflare 1.1.1.1 và 1.1.1.2, Google, Quad9, NextDNS); tự vượt chặn; DNS chỉ cho trang bị chặn; đi thẳng như Safari khi mọi đường vòng bị cắt; đổi cài đặt 60 lượt liên tục, lâu nhất 0,8 giây; đổi cài đặt giữa lúc tải, 120/120 lần xong. Mỗi trang 0,4 đến 1,7 giây.

**Dựng lại được đúng kiểu hỏng trong video (lượt 51925997479):** cho trình duyệt trỏ vào một cổng không ai nghe thì mọi trang, mọi DNS đều hỏng sau 0,02 đến 0,5 giây (mã -1004), Safari không bị. Giống hệt video, nên khả năng (a) ở mục 37 (cổng trong máy chết) là đáng ngờ nhất; vẫn là suy ra, chờ nhật ký từ máy Sơn. Bản 12 không tự thoát ra được; mã mới tự đưa lại cổng và mở được cả ba trang thử, mất khoảng 1,5 giây mỗi trang. Bài "mạng: trình duyệt trỏ vào cổng chết" giữ lại để kiểm mỗi lần.

**Sửa thêm:** câu hỏi DNS gửi từ trước lúc đổi cài đặt mà bị cắt thì không còn làm DNS vừa chọn bị xếp cuối hàng một phút (`era`).

**Không phải lỗi của app:** Mullvad (máy GitHub không nối tới được); trên máy giả lập đang nặng, WebKit có lúc mất 20 đến 60 giây mới bắt đầu mở trang, chưa có kết nối nào tới cổng.

## 39. Ba chỗ mạng theo bản Android mới nhất (26/12, Sơn 17:02: "Thêm vào Bản 13"; có trong Bản 13)
Theo `WebFrag.java` của readerPM ở `0743508` (HANDOFF Android 15bi–15bk). Bên đó **chưa chứng minh được** kiểu nào qua được Wi-Fi của Sơn: `many` bị cắt ngay, `both` nhận 1–3 KB rồi bị đóng hoặc im. Nếu kiểu nào cũng hỏng thì chỉ còn 4G hoặc VPN.
1. **Hai kiểu tách có nghỉ** (`ClientHello.Cut`): `slow` = hai bản ghi TLS, nghỉ 0,3 giây giữa hai phần; `slow2` = một bản ghi trong ba gói TCP, nghỉ 0,5 giây. Chọn được ở Mạng và DNS → Cách tách gói. Tự thử theo thứ tự: kiểu đang chọn (với từng DNS), `both`, `tcp`, `many`, `slow`, `slow2`, `tls`, nguyên gói. Im 6 giây (trước là 10) thì sang kiểu kế; cả đường vòng được 38 giây (trước 25), cả kết nối 52 giây (trước 45).
2. **Nhớ riêng cho từng loại mạng** (`RouteMemory`): khoá là `tên miền gốc|Wi-Fi`, `|4G/5G`… Cách nhớ từ Bản cũ (không có loại mạng) bị bỏ.
3. **Chấm kiểu tách theo cả kết nối** (`TunnelLine.judge`, `prove`): có trả lời đầu chưa tính là vào được; phải chờ trình duyệt gửi tiếp (bắt tay xong) mới nhớ. Máy chủ hay bộ lọc cắt, đóng, hoặc im 6 giây khi chưa bắt tay xong thì kiểu đó vào `badCuts` của máy chủ trên mạng ấy (chỉ giữ tới khi tắt app), lần sau bỏ qua; kiểu nào cũng hỏng thì xoá và thử lại từ đầu. Trình duyệt tự đóng, mất mạng hay đổi mạng giữa chừng thì không chấm. Trang chính bị cắt kiểu này thì `BrowserTab.recover` tự tải lại, mỗi lượt một kiểu, tối đa 8 lượt.
4. **Nhật ký** thêm dòng "đóng sau N giây, nhận …, gửi …", "HỎNG giữa lúc bắt tay, tách …" và "bắt tay xong, đã nhớ cách này cho Wi-Fi".

Bài thử mới có một bộ lọc giả (`SelfTest.Filter`): ghép lại lời chào đã tách, cho 1.386 byte đi qua rồi cắt hoặc im, chỉ để lọt khi hai mảnh cách nhau từ 0,25 giây. Đây là bộ lọc mình tự đặt ra để thử phần tự đổi kiểu, **không phải** bằng chứng về bộ lọc thật của nhà mạng. Sơn 17:03 dặn chỉ chạy nhóm bài mạng.

**Kết quả (chỉ nhóm bài mạng và hai kiểu tách mới):** lượt 51932310093 (Apple Silicon) và 51932373444 (Intel), mã `3c45648`: 20 bài đạt, `slow` và `slow2` mở được 4 trang thật (0,5–2,1 giây trên Apple Silicon). Một bài hỏng vì trang nằm sẵn trong bộ nhớ đệm, bài thử viết sai; sửa ở `44cdc76`, cùng lúc rút thời gian chờ im từ 8 xuống 6 giây. Lượt 51934678061 (Intel, `44cdc76`, chỉ các bài "có trả lời rồi…"): đạt cả ba; bị cắt ở `both`, `tcp`, `many` rồi vào bằng `slow`, 5 giây từ lúc nối tới lúc bắt tay xong; bộ lọc im lặng thì cả trang mất 25 giây ở lần đầu, lần sau đi thẳng. Lượt 51934013957 không lấy được máy, 51937101800 huỷ vì không cần nữa.
**Chưa thử:** Wi-Fi và 4G thật của Sơn, đổi mạng thật. Nhờ Sơn gửi nhật ký mạng khi trang không vào, tìm dòng "HỎNG giữa lúc bắt tay" và "đã nhớ cách này" để biết kiểu nào qua được.

## 40. Nhật ký thật đầu tiên của đường vượt chặn (26/12 18:40, Bản 13, Wi-Fi của Sơn; chưa sửa)
Cùng một trang (sau Cloudflare), cùng Wi-Fi: đi thẳng hiện sau 0,3–0,9 giây; bật vượt chặn thì hỏng cả 17 giây rồi 11 giây.
**Nhật ký nói gì:**
- Cổng trong máy chạy đúng: hỏi được Cloudflare DNS qua chính cổng đó, có tách gói `both`. Vậy tách gói tự nó không bị chặn, chỉ hỏng với tên trang này.
- `both`, `slow`: nhận đúng 2.772 byte rồi im; `tls`: 2.772 byte rồi RESET; `tcp`, `many`, `slow2`: RESET ngay; **không tách, DNS của máy, địa chỉ khác: cũng RESET.** Không kiểu tách nào qua được. Android trên Wi-Fi này cũng thấy y vậy.
- Không phải do trộn hai lần bắt tay trên một kết nối: `TunnelLine` chỉ thử kiểu khác khi trình duyệt chưa nhận byte nào; `judge` xong thì đóng, WebKit mở kết nối mới (#3, #4, #5 là ba kết nối).
**Suy ra (chưa chứng minh):** mạng này chặn TCP theo tên trang, kể cả đã tách. Đi thẳng vào được vì WebKit dùng được HTTP/3 (QUIC, chạy trên UDP), còn qua cổng CONNECT thì chỉ có TCP. IPv6 thì ít khả năng hơn: lần thử bằng DNS của máy đã đi IPv4. Sơn 18:42: "bật dns cũng không vào được": nếu lúc đó tắt tách gói thì lời chào nguyên gói qua cổng cũng bị chặn, càng khớp với đoán này (chưa có nhật ký của lần đó). Khả năng còn lại, yếu hơn: gói tách làm bộ lọc cấm tạm địa chỉ đó, nên lần không tách sau cùng cũng bị cắt. Hướng sửa dưới đây đúng cho cả hai.
**Lỗi của app:** `lastResort` "như Safari" vẫn đi qua cổng nên vẫn là TCP, không thật sự như Safari; `recover` khi `isCut` tải lại tới 8 lượt mà không lượt nào cho trình duyệt đi thẳng.
**Đề xuất:** khi Tự vượt chặn bật thì trang nào cũng đi thẳng trước (không qua cổng); báo lỗi, hoặc khoảng 8 giây chưa hiện, mới chuyển sang vượt chặn; vượt chặn hỏng thì quay về đi thẳng. Nhớ cách vào được theo trang và loại mạng. Làm bằng `ProxyConfiguration.matchDomains`/`excludedDomains` (iOS 17), để từng tên miền đi một đường. Đổi lại: trang vào thẳng được thì nhà mạng thấy tên trang và dùng DNS của máy. Tắt Tự vượt chặn mà vẫn bật DNS riêng hoặc tách gói thì trang nào cũng qua cổng trước như cũ, hỏng thì cũng quay về đi thẳng. Cần xem thêm: máy chủ phim bị chặn trong một trang vào thẳng được.
**Đối chiếu với HANDOFF Android 15bl–15bp (đọc 26/12 18:55, bản 4.9 `2d781a8`; Sơn 18:49: "đi thẳng phải qua cronet"):**
- Đoán HTTP/3 ở trên **được bên Android xác nhận**: cùng Wi-Fi, Chrome vào được trang đó, tắt QUIC thì không vào được. Bộ lọc chỉ đọc TLS trên TCP. TCP thường (đi thẳng, không tách) trên Wi-Fi đó cũng bị cắt.
- WebView của Android không tự đi HTTP/3 được với trang bị chặn, nên 4.9 tải trang và lần trang gửi dữ liệu bằng Cronet. iPhone không cần Cronet: WebKit và `URLSession` có sẵn HTTP/3.
- **Cảnh báo cho iPhone:** Android 17:21 đi thẳng cũng vào được một lần rồi 17:35 hỏng, vì lần đó trình duyệt còn nhớ HTTP/3 từ lúc dùng 4G. iPhone vào được có thể do WebKit đọc bản ghi HTTPS trong DNS (thì trang mới cũng vào được), hoặc cũng do còn nhớ như vậy (`WebKit/AlternativeServices`). **Chưa biết là cái nào.** Trang bị chặn mà chưa từng mở, hoặc vừa xoá dữ liệu web, có thể hỏng khi đi thẳng.
- Nên phần sửa thêm hai việc: (a) tải trang đi thẳng với `URLRequest.assumesHTTP3Capable = true` (phải thử xem WKWebView có nghe không); (b) nhật ký ghi trang vào bằng HTTP/3 hay HTTP/2 (`performance.getEntriesByType("navigation")[0].nextHopProtocol`), để biết chắc.
- **Phim:** máy chủ chứa mảnh phim của trang đó bị chặn hẳn trên Wi-Fi nhà, cả HTTP/3, Chrome cũng không phát. Trên iPhone gần như chắc cũng vậy: xem bằng 4G. Đừng tốn công sửa phần này.
- Hai bản khác nhau thứ tự: Android thử hết kiểu tách rồi mới đi thẳng (lần đầu mất khoảng 70 giây); iPhone đề xuất đi thẳng trước.

## 41. Đi thẳng trước, HTTP/3, hỏng mới qua cổng (26/12, Sơn 18:51: "Sửa đi"; có trong Bản 14)
**Đo được trên iPhone giả lập** (`thu.yml` có chữ "thẳng" trong `bai` thì dựng mạng giả bằng `pfctl` và `/etc/hosts`: cloudflare-quic.com, www.cloudflare.com, developers.cloudflare.com bị cắt TCP còn UDP vẫn qua; www.debian.org bị trỏ về 127.0.0.1; www.kernel.org bị trỏ vào chỗ im lặng):
- TCP bị cắt: WebKit mở bình thường thì **hỏng**, đặt `URLRequest.assumesHTTP3Capable` thì **vào bằng HTTP/3**. WKWebView có nghe lệnh này. Xin một lần thì kho web nhớ, các lần sau (kể cả ảnh, khung con, 35 giây sau) tự dùng HTTP/3. Vậy lúc 18:34 Sơn đi thẳng vào được là vì iPhone còn nhớ HTTP/3 từ trước.
- **Còn khai một proxy nào cho kho web, dù chỉ cho tên miền khác (`matchDomains`, `excludedDomains`), là WebKit thôi dùng HTTP/3 ở mọi trang.** `URLSession` cũng vậy.
- WebKit nối trước tới máy chủ ngay khi nhận `load`, trước cả `decidePolicyFor`. Nối vào chỗ im lặng thì yêu cầu sau tới cùng máy chủ xếp hàng chờ khoảng 60 giây, đổi proxy giữa chừng không cứu được. Nên phải biết đường trước khi gọi `load`.

**Cách làm:**
1. **Dò đường** (`WebTunnel.scout`): bắt tay TLS thẳng; hỏng hoặc quá 1,2 giây thì bắt tay QUIC; hai cái hỏng hoặc quá 3 giây thì bắt tay qua cổng trong máy. Đường nào thông trước thì lấy, nhớ nửa giờ. Không gửi yêu cầu gì, chỉ bắt tay. Trang thường mất 20–550 mili giây, chỉ ở lần đầu.
2. **Trang chính** (`BrowserTab.go`, `pickRoad`): `.direct` để WebKit tự đi; `.quic` thì gỡ hết proxy (`setBare`) và mở ngầm `/robots.txt` bằng HTTP/3 cho WebKit nhớ (`QuicHint`); `.bypass` thì ghi vào danh sách qua cổng.
3. **Danh sách** (`RouteMemory.marks`, `net.paths`): tên miền + loại mạng → qua cổng hoặc đi thẳng, 14 ngày. Tự vượt chặn bật: chỉ tên miền trong danh sách mới qua cổng (`matchDomains`). Tắt mà có DNS riêng hay tách gói: mọi trang qua cổng, trừ trang cổng chịu thua (`excludedDomains`). DNS đã chọn cố ý chặn trang thì không cho đi thẳng.
4. **Trang vẫn hỏng** (`recover`): đi thẳng hỏng → dò lại và xin HTTP/3 → qua cổng; qua cổng hỏng → các kiểu tách → đi thẳng. Mỗi đường một lần, rồi báo lỗi.
5. **Máy chủ phụ:** khung con 8 giây chưa hiện, link phim, ảnh cùng tên miền gốc bị hỏng (`LostFileScript`) thì dò; đổi đường được thì tự tải lại nếu trang vừa mở dưới 12 giây, không thì hiện lời nhắc để bấm.
6. **Tải phim, xem phim web:** vẫn qua cổng trước; cổng chịu thua mà đi thẳng được thì dùng phiên không proxy và xin HTTP/3 (`DownloadNet`).
7. **Nhật ký** thêm: "dò …: chỉ HTTP/3 tới được", "tải xong bằng HTTP/3, đi thẳng".
8. Cài đặt: khi Tự vượt chặn bật thì giấu công tắc "Dùng DNS này cho mọi trang", vì trang vào thẳng được không dùng DNS riêng.

**Kết quả trên iPhone giả lập** (máy `macos-15`, 14 bài "đi thẳng", 20 bài "mạng", 7 bài "kết nối"): đạt hết. Lượt 51955991894 (`7d6b083`) còn hỏng một bài: chọn DNS riêng mà mở trang ngay sau một trang HTTP/3 thì trang đó đi thẳng, không qua DNS riêng, vì WebKit đã nối trước khi app khai lại cổng. Sửa ở `f44c591` (khai lại cổng rồi mới gọi `load`), lượt 51957755552 chạy lại nhóm "đi thẳng" thì đạt cả.
- Mạng cắt TCP: trang vào bằng HTTP/3 sau 2,8 giây. DNS sai: vào qua cổng sau 1,9 giây, lần sau 0,6 giây. Máy chủ im lặng: 10 giây. Khung con bị chặn: tự đổi đường sau 8,5 giây. Tải phim qua cổng hỏng: lần hai đi thẳng bằng HTTP/3, 1,3 giây. Trang không có thật: báo lỗi sau 1,3 giây.
- **Đừng dùng `macos-15-intel` cho các bài HTTP/3:** ở máy đó file lớn tải bằng HTTP/3 đứng giữa chừng, cả khi dùng `URLSession` trần, còn trang nhỏ vẫn được. Mã y hệt chạy trên `macos-15` thì đạt.
**Chưa thử:** Wi-Fi và 4G thật của Sơn, đổi mạng giữa chừng. Phim của trang bị chặn trên Wi-Fi nhà nhiều khả năng vẫn không phát (mục 40).

## 42. Đối chiếu với bản Android ngày 28/12 (`docs/HANDOFF-iOS-28-12.md` ở nhánh Android `dev`; chỉ đọc mã, chưa sửa)
| # | Việc | iPhone hiện nay |
|---|---|---|
| 1 | Ô kiểm tra Cloudflare | **Thiếu, dễ bị y như Android.** `CaptureScript` thay `fetch`, `XMLHttpRequest.open`, `Worker`, `createObjectURL` ở mọi khung, không chừa `challenges.cloudflare.com` hay `/cdn-cgi/challenge-platform/`. `PagePlayerScript`, `AdPageScript`, `Scriptlets` cũng chạy mọi khung; quy tắc chặn mạng chưa chừa hai chỗ đó. **Sơn mở trang kiểm tra trên Bản 14, 5G, 28/12 08:02: "Verification failed", mọi mục chẩn đoán đều đạt mà ô vẫn hỏng.** Khớp với việc app sửa hàm gốc, chưa chứng minh tới khi thử bản đã sửa |
| 2 | SubtitleCat | Tìm, tải, bật ngay trong trình phát: có. Link không có `/` đầu: mẫu lọc đã nhận. Thiếu: báo riêng "có kết quả mà không đọc được", đọc trước 8 bản để đưa bản có tiếng Việt lên đầu, số trang trong tên file. **Lỗi chắc theo mã:** tên lưu chỉ gồm tiếng + tên bản, hai bản cùng tên thì file sau đè file trước (`SavedSubtitles.save`) |
| 3 | Kiểu chữ | Có cỡ và vị trí. Thiếu màu, phông, nét, viền, đổ bóng, nền. Tên tuỳ chọn `--freetype-…` trong VLCKit chưa kiểm |
| 4 | Dọn chữ Nhật lặp, bỏ dòng rên thở | Thiếu. `SpeechText.isNoise` chỉ bỏ "The.", "I", một chữ lẻ |
| 5 | Câu Nhật tối đa 4 giây | Thiếu. `max_speech_duration` = 15 cho mọi tiếng |
| 6 | Bảng tên cho Hy-MT3 | Không cần, iPhone không có Hy-MT3 |
| 7 | Tự sang tập kế | Có từ Bản 12 |

- Đề xuất: Bản 15 làm 1, 2, 4, 5 và 3 (mục 3 vẽ minh hoạ cho Sơn duyệt trước).
- Sơn từng báo iPhone không tải được một mô hình (nghi DPDFNet). Kiểm 28/12: file trên máy chủ còn, đúng cỡ và SHA-256 khai trong app. Chưa biết nguyên nhân, cần dòng chữ báo lỗi trên máy.

**Sơn 28/12 08:03 đính chính:** Wi-Fi không vào được trang hôm 26/12 (mục 40, 41) là một mạng khác, KHÔNG phải Wi-Fi nhà. Wi-Fi nhà chưa thử, Sơn sẽ thử sau. Mạng đó có thể có chủ quản lý đặt chặn: không làm thêm phần vượt chặn cho nó, dùng 5G.

**Rà thêm bản Android (28/12, "có gì có thể thêm không"; chỉ đọc mã, chưa làm):**
| # | Việc | Ghi chú |
|---|---|---|
| 6 | Mảnh phim 404 lúc có lúc không | Android 15ay, đã dựng lại bằng máy chủ giả. iPhone: `HLSDownload` hỏi thêm 2 lần rồi bỏ mảnh, thiếu quá 2% là dừng. Nên để dành mảnh 404/410, hỏi lại theo vòng (10, 20, 40, 60, 90, 120 giây), ghi lời JSON của máy chủ. Có thể là nguyên nhân phim dừng ở khoảng 30% ngày 23/12 |
| 7 | Xem ngay phim web trên mạng chậm | `HLSProxy.aheadCount` = 3, Android 15bh nâng lên 5 mảnh song song |
| 8 | "Mở lại kiểu nguyên bản" cho một thẻ | Android 15bq: không chèn mã, không chặn, tên trình duyệt thật. Đi cùng mục 1. Tên trình duyệt của iPhone đang ghi cứng `Version/18.0`, nên lấy theo iOS thật |
| 9 | Xem ảnh, đọc file chữ trong Thư viện | Bấm vào hiện không có gì xảy ra (`FolderContent.rows`), chỉ Telegram xem được |
| 10 | Đánh dấu đã xem, Danh sách của tôi | Chưa có |
| 11 | Lưới ảnh bìa, gom các bản cùng mã, lấy thông tin cả thư mục | Có ảnh bìa nhỏ trong danh sách, chưa có lưới. Việc lớn |
| 12 | Phụ đề AI của PikPak (Premium) | `AiSubtitle.java`: gửi tiếng lên PikPak, khoảng 115 MB mỗi giờ. Nhẹ máy hơn nghe trên iPhone. Giao thức không chính thức, việc lớn |
| 13 | Vạch chương trên thanh tua | VLC đọc được chương |
| 14 | "Xem gì hôm nay?", phim thu nhỏ trong app, xuất/nhập file đăng nhập | Thích thì làm |
| 15 | Nút khiên trên thanh địa chỉ | Sơn hỏi 28/12 08:07. Tắt chặn theo trang đã có nhưng nằm trong ⋯ → Chặn quảng cáo → "Chặn trên <trang>". Đề xuất: khiên trong ô địa chỉ, chạm là bật/tắt cho trang đang mở rồi tải lại, giữ tay mở bảng đầy đủ; đang tắt thì khiên gạch chéo. Vẽ minh hoạ cùng mục 3. Chờ Sơn đồng ý |
- iPhone không làm như Android: báo tải xong lúc app đóng, tải nền lâu. Bộ nghe nặng, dịch trên máy, torrent: Sơn đã bỏ.
- Đề xuất: Bản 15 = 1 tới 9. Mục 10 tới 14 để Sơn chọn cho bản sau.

## 43. Trình duyệt trong app so với Safari (28/12, Sơn 08:08: "Thêm cho anh kéo trang web là refresh trang nhé, kiểm tra cái webview trong app có khác gì safari không để bổ sung"; chỉ đọc mã, chưa viết)
Cùng bộ máy WebKit nên trang vẽ ra như nhau. Khác ở phần app phải tự lo:

**Sửa trong Bản 15 (đề xuất):**
| # | Thiếu gì | Chỗ trong mã |
|---|---|---|
| 16 | Kéo xuống để tải lại | gắn `UIRefreshControl` vào `web.scrollView` ở `BrowserTab.wake`; gọi `reload()` để giữ phần dò đường; tắt lúc đang chọn phần tử |
| 17 | Trang bảo gửi ảnh, bấm "Chụp ảnh" thì **app có thể văng** | `project.yml` thiếu `NSCameraUsageDescription`, `NSMicrophoneUsageDescription`; chưa có `requestMediaCapturePermission` |
| 18 | Trang hỏi tên, mật khẩu bằng hộp của trình duyệt (router, trang quản lý NAS) | không có `didReceive challenge`, trang chỉ báo 401. Chỉ hỏi cho Basic, Digest; không bỏ qua chứng chỉ sai |
| 19 | Nút tải file trang tự tạo (`blob:`, `<a download>`), file phải gửi biểu mẫu mới có | chưa có `shouldPerformDownload`, `WKDownload`; hiện hỏi lại bằng GET nên có thể ra file hỏng |
| 20 | Đăng nhập bằng cửa sổ bật lên (Google, Facebook...) | `createWebViewWith` luôn trả `nil`, chặn cả `about:blank`: trang mất cửa sổ con nên không xong. Cho mở thẻ con thật khi Sơn bấm Mở; giữ `opener` |
| 21 | Tên trình duyệt ghi cứng `Version/18.0` | Safari iOS 27 khai `iPhone OS 18_7` và `Version/27.0`. Lấy theo iOS của máy |

**Tiện ích Safari có, app chưa có, để Sơn chọn:** 22 thẻ riêng tư (kho web tạm); 23 cỡ chữ trang (`pageZoom`); 24 mở lại thẻ vừa đóng; 25 thanh địa chỉ tự thu khi cuộn; 26 dịch trang; 27 chế độ đọc.
**Không làm được với bản tự cài bằng Apple ID miễn phí (theo hiểu biết chung, chưa thử):** passkey, đồng bộ iCloud (dấu trang, lịch sử, mật khẩu mới), tiện ích mở rộng của Safari cài từ App Store.
**App hơn Safari:** bắt video, tải phim, chặn quảng cáo, chọn phần tử để ẩn, DNS riêng.
Đã có sẵn, khỏi làm: vuốt mép để lùi, tìm trong trang, trang cho máy tính, hộp hỏi của trang, giữ tay vào link, toàn màn hình, tự tải lại khi iOS tắt trang.

## 44. Bản 15: viết hết mục 1–27 (28/12, Sơn 08:14: "Em viết hết từ 1 đến 27 luôn, build rồi test sửa sau")
| # | Đã làm | File |
|---|---|---|
| 1 | Mã của app không chạy trong khung kiểm tra của Cloudflare, bộ chặn cũng chừa các khung đó. Người dùng tự bấm ô, app không giải hộ | `Browser/CheckFrame.swift` |
| 2 | SubtitleCat: có tiếng Việt lên đầu, trùng tên không đè nhau, báo khi trang đổi kiểu, "Dịch bằng … khi xem" | `Subtitles/SubtitleCat`, `SubtitleSearchSheet` |
| 3 | Kiểu chữ: màu, phông, đậm, viền, bóng, nền; chữ rời app tự vẽ, chữ trong phim đưa cho VLC (`freetype-*`) | `Subtitles/SubtitleLook.swift`, `Sources/Fonts` |
| 4, 5 | Bỏ chữ Nhật lặp, bỏ dòng chỉ có tiếng thở (tắt được), phim Nhật mỗi câu tối đa 4 giây | `Speech/HeardWords.swift`, `SpeechEngine` |
| 6 | Mẩu bị 404/410 để dành, hết lượt đầu hỏi lại theo vòng 10, 20, 40, 60, 90, 120 giây (còn lấy thêm được thì tối đa 12 vòng), thử cả không Referer. Thiếu quá 5% mới báo hỏng. Bảy mẩu liền bị từ chối thì hỏi lại danh sách, danh sách còn thì đi tiếp | `HLSDownload.Book.postpone`, `askAgain` |
| 7 | Xem ngay tải trước 5 mẩu | `HLSProxy.aheadCount` |
| 8, 15–27 | Trình duyệt: nguyên bản, khiên, kéo tải lại, camera/micro, hộp mật khẩu, tải `blob:`, cửa sổ con thật, tên đúng đời iOS, riêng tư, cỡ chữ, mở lại thẻ, thanh tự thu, dịch trang (Google), chế độ đọc (Readability của Mozilla) | `BrowserTab`, `PrivateStore`, `WebDownloads`, `PageTranslator`, `ReaderMode` |
| 9 | Xem ảnh (vuốt, phóng to), file chữ, PDF/Office (QuickLook) | `Library/FileViewer.swift` |
| 10 | Đã xem (tự đánh dấu khi quá 90% và còn dưới 2 phút, hoặc hết phim), Danh sách của tôi | `Library/MyFilms.swift` |
| 11 | Lưới ảnh bìa, gom bản cùng mã (bấm thì hỏi), lấy thông tin cả thư mục | `Library/FilmGroups.swift`, `Movies/MovieBatch.swift` |
| 12 | Phụ đề AI của PikPak (WebSocket) | `Speech/PikPakEar.swift` |
| 13 | Vạch chương trên thanh tua, nút Chương (khi phim có từ 2 chương) | `PlayerModel.readChapters`, `PlayerView.chapterMarks` |
| 14 | "Xem gì hôm nay?", phim thu nhỏ trong app, file đăng nhập `.pkcred` dùng chung với Android (không có khoá Gemini, Groq) | `Library/PickDeck.swift`, `Player/MiniPlayer.swift`, `Settings/LoginFile.swift` |

- Lưới, gom bản, lấy thông tin: trong menu xếp thứ tự của thư mục. File đăng nhập: Cài đặt → Tài khoản. Thu nhỏ: menu ⋯ của trình phát.
- **Bài học:** `overlay` và `fullScreenCover` gắn ngoài `.environment(...)` thì không nhận được đối tượng, phải truyền lại. Thiếu `playback` ở `PlayerView` làm mở phim là văng; bài bấm thử bắt được trước khi phát hành.
- Bài thử mới: `bam-thu-vien` (`UITests/LibraryTests`), `bam-web` (`UITests/BrowserTests`), "file đăng nhập", "gom bản", "HLS đứt" thêm mẩu 404 lúc có lúc không.
- **Đã đạt trên iPhone giả lập:** khiên, kéo tải lại, thanh tự thu, chế độ đọc, dịch trang bằng Google, thẻ riêng tư; trang thử của Cloudflare hiện "Success!" (trang đó dùng khoá thử luôn cho qua, nên **chưa chứng minh** ô thật chạy được); xem ảnh, chữ, gom bản, danh sách, đã xem.
- **Chưa thử được, phải nhờ máy thật:** ô Cloudflare thật, phụ đề AI của PikPak (cần tài khoản Premium), camera và micro, cửa sổ đăng nhập, hộp mật khẩu trang, ảnh bìa và lấy thông tin cả thư mục trên kho thật, kho phim 404 thật.
- **Bài bấm thử còn bắt được một lỗi nữa:** chữ phụ đề tự vẽ mất dòng cuối, vì SwiftUI làm tròn khung xuống một phần ba điểm. Đã sửa ở `f36e536`, có bài thử "kiểu chữ: câu không mất dòng".
- Phim thu nhỏ rồi mở to lại, vạch chương, "Xem gì hôm nay?": đạt trên giả lập (lượt 52226426390, 52211358553).
- Chạy hết các bài ở `macos-15-intel` (52207232580): phần còn lại đạt. Hỏng: nhóm "đi thẳng" (cần mạng giả và `macos-15`, mục 41; lần này máy `macos-15` hết chỗ nên **chưa chạy lại cho Bản 15**), Mullvad (như trước), "cổng trong máy bị chiếm" (lúc chạy lại, trang có đi qua cổng nhưng máy chậm quá 50 giây).
- Ghi chú bản do workflow lấy từ tên commit; phiên làm việc không được sửa bản đã phát hành (403). Ghi chú Bản 15 có câu "ô kiểm tra Cloudflare chạy được" là nói quá: chưa thử với trang thật. Lần sau commit sửa lỗi dịch, bài thử thì đặt tên bắt đầu bằng "HANDOFF" để khỏi lọt vào ghi chú.

**Sơn thử theo thứ tự:** (1) mở một phim bất kỳ, phụ đề đủ dòng; (2) trang có ô Cloudflare hỏng hôm 28/12, bấm ô; còn hỏng thì ⋯ → Mở kiểu nguyên bản; (3) khiên, kéo tải lại, thanh tự thu; (4) dịch trang, chế độ đọc, thẻ riêng tư; (5) đăng nhập một trang bằng cửa sổ bật lên; (6) phim web hay bị 404; (7) thư mục PikPak: lưới, gom bản, lấy thông tin cả thư mục; (8) thu nhỏ phim; (9) kiểu chữ, SubtitleCat; (10) phim Nhật: câu ngắn, bỏ dòng thở, nhờ PikPak nghe; (11) xuất, nhập file đăng nhập với máy Android; (12) Wi-Fi nhà với Tự vượt chặn (còn nợ từ Bản 14).

## 45. Bản 16: phụ đề theo Android 4.9.1 (28/12 15:03, Sơn: "Dựng và build cả 4 đi em")
1. **SubtitleCat, phim có mã Nhật** (`MovieCode.find` trên chữ đang tìm): bản từ tiếng Nhật lên đầu, rồi Trung, tiếng khác, Anh cuối (`Result.place`, `fromJapaneseFirst`); dòng đầu ghi "Nên chọn để dịch" khi là Nhật hoặc Trung. Phim không có mã: bản có tiếng Việt lên đầu như cũ.
2. **Bản gốc để dịch** (`Result.source`): tiếng gốc của bản → Nhật → Trung → Anh → bản đầu.
3. **So sánh hai bản** (`SubtitleModel.second`, `toggleCompare`, `choose`, `swap`): A màu đã chọn, B vàng (A vàng thì B trắng), chữ 85%. Bảng Phụ đề giữ mở khi đang so sánh; bấm bản A là đổi chỗ. A có thể là phụ đề AI hoặc bản đang dịch, B chỉ hiện nguyên văn file. File mới tải lúc so sánh vào chỗ B, trừ "Dịch khi xem" thì làm bản A.
4. **Thư mục phụ đề** `Documents/Phu de` (`SubtitleFolder.swift`): app Tệp thấy được; file cũ trong thư mục ẩn tự dồn về lần mở đầu; ghi nhớ file nào của phim nào ở `phu-de.json` (mã băm); nhận theo ghi nhớ, mã phim, rồi tên. Xem chữ, đổi tên (giữ phim và giờ đã chỉnh), gửi, xoá, chọn file ở nơi khác. Mở từ bảng Phụ đề hoặc Cài đặt → Phụ đề. Tên file như Android: `MÃ · SubtitleCat 889 · Tiếng Việt.srt`.
- **Đạt trên giả lập (lượt 52260615230):** SubtitleCat với **trang thật** (34 bản, tải được file 1.092 câu), đọc trang và thứ tự, thư mục, so sánh, phụ đề sớm muộn, kiểu chữ; xem ảnh bảng Phụ đề và hai bản trên hình. Bài thử: "SubtitleCat", "thư mục phụ đề", "so sánh hai", ảnh `--so-sanh`.
- **Chưa thử:** phim mã Nhật trên trang thật, dịch khi xem bằng khoá thật, chép file từ app Tệp trên máy thật.
- Lỗi "Syntax error in regexp" (Android 15bv) không có ở iPhone.
- Máy Mac của GitHub hay hết chỗ (lượt bị "not acquired by Runner"): gọi lại cả hai loại máy, cái nào có trước thì dùng.

**Sơn thử theo thứ tự:** (1) mở lại phim từng tải phụ đề ở bản trước, phụ đề còn đó; (2) tìm SubtitleCat một phim mã Nhật, xem thứ tự và "Nên chọn để dịch", bấm Dịch khi xem; (3) tải thêm một bản, So sánh hai bản, đổi chỗ A và B; (4) Mở thư mục phụ đề: xem chữ, đổi tên, gửi; (5) chép một file .srt vào Phu de bằng app Tệp rồi mở phim cùng mã.

## 46. Văng khi mở "Tìm trên SubtitleCat" trong trình phát (28/12 16:35, Sơn gửi nhật ký Bản 15, ba lần 15:09–15:11; đã sửa, CHƯA dựng)
- **Nguyên nhân:** từ Bản 15 `SubtitleSearchSheet` cần `Translators` (nút "Dịch bằng … khi xem"), nhưng trình phát mở bằng `fullScreenCover` nằm NGOÀI các dòng `.environment(...)` của `RootView` nên không nhận được. Nhật ký: `Environment … Observable` → `_assertionFailure`. Bản 16 vẫn còn.
- **Sửa** (`7f780b8`): bảy dòng `.environment` chuyển xuống cuối cùng của `RootView.body`, sau mọi `overlay`, `sheet`, `fullScreenCover`; bỏ các chỗ truyền tay. Đừng gắn thêm màn nào sau các dòng đó.
- **Vì sao bài thử không bắt được:** bài SubtitleCat chỉ thử phần tìm và tải, không mở màn; màn mở bằng `--screen` lại được truyền tay đủ thứ. Nay có bài "mở bảng" (`--so-sanh --mo tim|thu-muc|ten|am-thanh`): mở từng bảng ngay trong trình phát rồi xem app còn chạy không. Chạy bài này trước mỗi lần dựng.
- **Đạt trên giả lập (lượt 52267571022):** cả năm bảng (Phụ đề, Tìm trên SubtitleCat, Thư mục phụ đề, Bảng tên riêng, Âm thanh) mở trong trình phát, app còn chạy; SubtitleCat ra danh sách thật ngay trong màn đó.

## 47. Sơn thử Bản 16 (28/12 18:12, theo danh sách 23 mục) và phần sửa cho Bản 17 (CHƯA dựng)
**Ổn:** ô Cloudflare vào được trang thật; mạng ở nhà bình thường (một mạng khác vẫn chặn như cũ, không làm thêm); khiên; kéo tải lại; lưới, gom bản, lấy thông tin cả thư mục; Danh sách của tôi, đã xem; Xem gì hôm nay; thu nhỏ trong app; tải mô hình nghe; PikPak nghe được phim Nhật thật.
**Ổn thêm (19:07):** dịch trang, đọc, cỡ chữ, thẻ riêng tư, mở lại thẻ; xem ảnh, chữ, PDF. **21:14:** vạch chương và nút Chương.
**Chưa thử:** tải phim web hay 404; đăng nhập bằng cửa sổ;  kiểu chữ; câu ngắn phim Nhật; mọi việc với file phụ đề (vướng lỗi văng mục 46); file đăng nhập.
**Đã sửa:**
1. **PikPak nghe nhưng Gemini dịch** (Sơn hỏi): bản cũ bỏ mất `target_language` của Android. Nay có hai dòng: "Nhờ PikPak nghe và dịch" (`Kind.pikpakVi`, gửi `target_language: vi`, không gọi Gemini/Groq, nhãn "AI · PikPak") và "Nhờ PikPak nghe, app dịch" (như cũ, dùng được bảng tên riêng). Hai loại cất chữ riêng. Mở lại phim thì theo loại dùng gần nhất.
   - Ghép gốc với dịch: `Speech/PairedLines.swift`. Máy chủ (Soniox) gửi khúc gốc có giờ rồi tới khúc dịch không giờ; số câu khớp thì mỗi câu một dòng, lệch thì gộp cả khúc.
   - **Chưa thử với máy chủ thật**, chỉ thử phần ghép bằng dữ liệu giả.
2. **Ô tìm phim đè lên tiêu đề khi vào thư mục từ kết quả tìm** (ảnh 18:00): `.searchable` của hệ thống còn mở khi chuyển màn. Nay màn tìm tự vẽ ô nhập.
3. **Nền màn tìm chỉ rộng bằng dòng chữ** (ảnh 18:10): thiếu `frame(maxWidth: .infinity)`.
4. **Nhãn "AI · Gemini" xuống ba dòng khi cầm dọc:** nay xuống dòng riêng dưới thanh trên, tên phim hiện dài hơn.
Bài thử: "PikPak dịch", `bam-tim` (`LibraryTests/testSearch`), "cầm dọc", "mở bảng".
**Kết quả thử (lượt 52283445170, iPhone giả lập):** "PikPak dịch" và năm bảng "mở bảng" đạt; ảnh `bam-tim` và "cầm dọc" cho thấy ô tìm, nền, nhãn AI đều đúng. `testSearch` báo hỏng một bước vì máy chậm, chờ chưa đủ 10 giây (các bước sau vẫn đạt); đã nới giờ chờ. Sau lượt này sửa thêm hai chi tiết nhỏ: chữ "Khoá" khi cầm dọc mà phim có chương, và không bật bàn phím khi quay lại màn tìm.
- Chạy lại sau hai chỉnh nhỏ (lượt 52286313498): `testSearch` và "cầm dọc" đạt hết.
- Bàn phím vẫn bật lại khi quay về màn tìm (iOS tự khôi phục), kéo danh sách là ẩn; chưa sửa, không ảnh hưởng gì khác.
5. **File .mkv không mở được bằng readerPM từ app Tệp, nút Chia sẻ** (Sơn 19:12, với file mẫu em gửi; chưa rõ anh mở bằng cách nào): `project.yml` nhận `org.matroska.mkv` nhưng không khai báo loại đó (`UTImportedTypeDeclarations`), iOS không biết sẵn. Đã khai báo mkv, webm, wmv, flv, rmvb (`21e1572`). Cách tạm trên Bản 16: Thư viện → Trên máy → Mở file. Bài thử: "mở phim từ app Tệp".
6. **"Mở file" bấm Open không có gì xảy ra** (Sơn gửi video 19:52, Bản 16, iOS 27): bảng chọn đứng im, không trả file. Khớp lỗi đã biết của app cài kiểu tự ký khi **mã ký khác mã app** (dùng profile của app khác mà giữ bundle ID): iOS cấp quyền file theo bundle ID nhưng kiểm theo mã ký (https://github.com/VoidyWay/FilePickerFixer; LiveContainer gọi là "Fix File Picker"). Chưa xác nhận trên máy Sơn, Bản 17 sẽ ghi mã ký ra dòng chữ cuối màn Trên máy.
   - **Sửa** (`99eca7d`): `Local/FilePicker.swift`. `AppSignature.opensInPlace` đọc `application-identifier` trong `embedded.mobileprovision`, trùng bundle ID mới mở thẳng file gốc; lệch, dùng chung hay không rõ thì xin bản chép (`asCopy: true`), dời vào thư mục readerPM rồi phát, trùng tên và cỡ thì không chép hai lần. Thay mọi `.fileImporter` (phụ đề, file đăng nhập, gửi file Telegram luôn xin bản chép). "Thêm thư mục" không có cách chép: hiện lời chỉ dẫn dời thư mục bằng app Tệp. File mở từ nút Chia sẻ cũng chép vào khi mã ký lệch.
   - **Đừng dùng lại `.fileImporter`.**
   - Cách khác không cần sửa mã: ký lại cho bundle ID trùng với profile, nhưng app thành app mới, mất đăng nhập và dữ liệu cũ.
   - Bài thử: "mở phim từ app Tệp", `bam-mo-file` (`-chi-chep YES` giả lập máy bị lệch).
   - **Kết quả (lượt 52307674495, iPhone giả lập):** kiểu nhận bản chép đạt trọn: chọn file trong bảng, bấm Open, phim phát, có vạch chương. Kiểu mở thẳng thì bảng trả file đúng, nhưng phim nằm sẵn trong thư mục readerPM nên app chỉ báo chứ không phát; đã sửa cho phát luôn, **chưa biên dịch lại**: chạy `bam-mo-file` trước khi dựng Bản 17.
7. **App Tệp không hiện thư mục readerPM lúc dời phim** (Sơn 21:05): app Tệp giấu thư mục của app khi trong đó chưa có gì. Trên Bản 16 chép một video từ app Ảnh vào là hiện, Sơn làm vậy thì được (21:14). Sửa (`1844ed4`): `LocalFiles.keepVisible()` luôn tạo sẵn `Phu de/Doc truoc.txt`, gọi lúc mở app và mỗi lần quay lại app. Bài thử: `bam-tep`.

- **Mọi sửa đổi của Bản 17 đã biên dịch và thử đạt (28/12 21:45, giả lập):** `bam-tep` (52311337529: trước khi app tạo Phu de thì app Tệp không hiện thư mục, sau thì hiện), `bam-mo-file` cả hai kiểu và "thư mục phụ đề" (52311342400). **Sẵn sàng dựng, chờ Sơn nói "build".** Trước khi dựng chạy lại "mở bảng".

**Đã vào Bản 17** (dựng 28/12 21:57). Trước khi dựng rà lại mã, thêm: phim mở từ nút Chia sẻ chép ngoài luồng chính.
**Sơn thử Bản 17 theo thứ tự:** (1) đang xem phim → Tìm trên SubtitleCat, tải một bản, câu dài đủ dòng; (2) Dịch bằng … khi xem; (3) phim PikPak → Nhờ PikPak nghe và dịch, xem dịch có khớp lời nói không; (4) Trên máy → Mở file, chụp dòng chữ cuối màn nếu có ghi mã ký; (5) So sánh hai bản; (6) Thư mục phụ đề; (7) kiểu chữ. Còn nợ từ trước: tải phim web hay 404, đăng nhập bằng cửa sổ, câu ngắn phim Nhật (nghe trên máy), file đăng nhập với máy Android.

## 48. "Nhờ PikPak nghe và dịch" chậm (Sơn 29/12 01:23, thử Bản 17), đã vào Bản 18
Sơn: app PikPak dịch rất mượt; app mình để PikPak nghe rồi Gemini dịch thì ra chữ, chuyển sang PikPak nghe và dịch thì lâu. Đã đối chiếu với `AiSubtitle.java`.
**Vì sao chậm (đọc từ mã, chưa đo trên máy chủ thật):**
1. Android hiện mảnh dịch ngay khi tới, cả mảnh chưa chốt. Bản 17 giữ cả khúc tới khi khúc gốc sau bắt đầu, vì `hasMore` gần như luôn đúng lúc phim nói liên tục (tin nào cũng có chữ gốc chưa chốt).
2. Android không dừng phim. Bản 17 bắt đứng chờ đủ 12 giây chữ, mà chữ lại ra trễ như trên.
3. Nếu máy chủ không gửi chữ gốc thì Bản 17 gần như không bao giờ cắt câu khi phim nói liên tục.
**Đã sửa:**
- `PairedLines.draft`: phần đã dịch của khúc đang mở, dịch tới câu nào hiện câu đó. `Hearer.Event.draft`, `HeardFilm.draft` (không cất), `HeardFilm.ready(from:)` tính cả câu dở. Xong câu thì vào `lines` như cũ.
- `PairedLines.translate` tự ngắt câu khi không có chữ gốc. Cắt khúc theo lúc bản dịch im, không xét `hasMore`.
- Chỉ chờ 2,5 giây chữ, tối đa 10 giây rồi cứ phát (`PlayerModel.checkReady`, riêng `pikpakVi`; `pikpak` vẫn 12 giây). Chữ tới trễ một chút vẫn hiện 1,5 giây.
- `Speech/PikPakTrace.swift`: số đo của lượt nghe (nối, chữ đầu, độ trễ, bản dịch có giờ hay không), không có lời phim hay tên phim. Nút "Chép số đo" ở bảng Phụ đề khi đang dùng PikPak.
**Bài thử:** "PikPak dịch" có thêm máy chủ websocket giả (`FakeRelay`), nghe đúng tốc độ phim, luôn kèm chữ chưa chốt. Lượt 52358386275 (giả lập): chữ đầu và đủ để phát sau 3,8 giây; cả kiểu có chữ gốc lẫn chỉ có bản dịch đều ra đủ câu; năm bảng "mở bảng" đạt.
**Chưa thử với máy chủ thật.** Bản 18 Sơn thử: phim PikPak, bật kiểu này, xem 2–3 phút, tua một lần; còn chậm hay lệch thì bấm Chép số đo gửi lại.
- Rà lại trước khi dựng, sửa thêm (`63ec6a8`): `PairedLines.isBehind`, lời gốc tới trước vài câu mà bản dịch tới chậm thì chờ 4 giây mới cắt, để câu dịch tới sau không mất giờ. Lượt 52393738247 đạt.

## 49. Số đo Bản 18 trên máy chủ thật (Sơn 29/12 06:10) và nguyên nhân thật, đã vào Bản 19
Số đo: 132 mảnh chốt đều đếm là "gốc", 0 "dịch", không có chữ nháp, có giờ phim; chữ đầu ở 27 giây; tiếng gửi trước chữ khoảng 15,5 giây. Loại tin: `quota`, `tokens`. (Số đo Bản 18 không ghi kiểu nghe và chỗ bắt đầu; suy ra là kiểu có dịch vì mục này Sơn đang thử.)
**Nguyên nhân thật (mục 48 chỉ đúng một phần):** khi xin `target_language`, máy chủ gửi thẳng bản dịch trong `text`, có `start_ms`/`end_ms`, đã chốt, **không ghi `translation_status`**. App chỉ nhận mảnh ghi "translation" nên coi bản dịch là lời gốc, chờ bản dịch 8 giây mỗi khúc, dồn dòng dài. Android không bị vì chỉ bỏ mảnh ghi "original".
Đối chiếu cách máy chủ trả lời với dự án mở `tonyflux/pkp` (**GPL-3, chỉ đọc để hiểu giao thức, không chép mã**): mỗi tin `tokens` là một câu trọn, không sửa lại; phim đã có người nghe thì máy chủ trả ngay câu của mấy phút tới; một tài khoản chỉ mở một phiên; gửi dồn cục tiếng có thể làm lệch giờ câu; im 30 giây thì máy chủ tự tạm dừng, phải gửi `resume`; hết tiếng thì gửi `finalize`.
**Đã sửa (`4176356`):**
- `PikPakEar.take`: xin dịch thì mọi mảnh là bản dịch, trừ mảnh ghi "original". Mỗi tin cắt thành một câu.
- Kiểu có dịch: tiếng đi trước phim tối đa 15 giây, đầy dần gấp đôi tốc độ (`limit()`), theo chỗ đang xem (`FilmEar.follow`). Kiểu `pikpak` giữ nhịp cũ.
- Câu của PikPak không chồng nhau (`HeardFilm.insert`); câu về trễ được giữ 1,5 giây (`SubtitleModel.late`); chờ tối đa 6 giây.
- Phần đã cất của Bản 17, 18 kiểu này (ghi nhầm) thì bỏ, nghe lại.
- Số đo mới: kiểu nghe, bắt đầu ở giây nào, câu đầu ở giây nào, chữ sớm hay muộn so với phim.
**Bài thử:** `FakeRelay` có kiểu "thật". Lượt 52410441022 (giả lập) đạt cả ba kiểu.
**Chưa rõ:** "voice model" Sơn thấy trong app PikPak: chưa tìm được tài liệu nào nói tới, chờ ảnh của Sơn.

**Tìm hiểu thêm "voice model" (29/12 07:10), chưa có kết luận:**
- Sơn gửi `dcdn.log` và `config.db` trong thư mục PikPak (app Tệp): là phần mạng chia sẻ (DCDN) của PikPak, chỉ ghi lúc mở app, không dính tới phụ đề hay mô hình. Đừng đưa hai file này lên repo (có mã nhận dạng và khoá mã hoá của máy).
- App Store: PikPak iOS có "AI Subtitles" từ 2.3.0 (7/11); ghi chú tới 2.4.0 (8/12) không nhắc voice model. Không tìm thấy tài liệu nào khác.
- Phỏng đoán chưa kiểm: có thể là bộ nghe sẵn của iOS 26+ (`SpeechTranscriber`, tải mô hình theo từng tiếng qua `AssetInventory`, chạy trên máy) hoặc mô hình riêng của PikPak. Chờ Sơn chụp màn hình và thử tắt mạng với phim đã tải.
- **Ý tưởng cho app mình, chưa bàn xong:** thêm bộ nghe `SpeechTranscriber` (iOS 26+; có Nhật, Trung, Hàn, Anh theo bài viết, phải hỏi `supportedLocales` trên máy), không phải tự kèm mô hình. Chưa đo với phim.
- **Ảnh Sơn gửi 07:17 (PikPak iOS, bảng AI Subtitle):** Off / Auto-Detect Language / Auto-Translate, dòng con "Downloading... >> English", dưới cùng "Downloading Voice Model... 0%". Không ghi tên hay cỡ mô hình. Chỗ tiếng gốc cũng hiện "Downloading..." nên mô hình ít nhất dính tới việc nhận ra tiếng phim; có nghe trọn trên máy hay không thì chưa biết. Nhờ Sơn xem dung lượng app trước và sau khi tải (Cài đặt iPhone → Dung lượng).
- **Sơn báo 07:23:** tải xong voice model thì PikPak tăng "từ hơn chục MB đổ lên". Nhỏ hơn nhiều so với bộ nghe nhiều tiếng đang dùng (SenseVoice tải khoảng 160 MB), nên nghiêng về bộ dò giọng nói và nhận ra tiếng phim, còn nghe và dịch vẫn ở máy chủ. Suy đoán, chưa kiểm được.
- **Thêm trước khi dựng Bản 19 (`28afb92`):** kiểu có dịch chỉ đi trước phim 15 giây nên không còn tự ngắt lúc phim đứng; nay `HeardFilm.follow` ngắt sau 20 giây phim không chạy (`rest`), chạy lại thì nối tiếp. Lượt 52419985917 đạt "PikPak dịch" và "mở bảng".

## 50. Màu mới theo icon rồng (Sơn 29/12 09:31: "Thiết kế lại màu cho em reader ios nào, theo màu chủ đạo của logo icon ios"), MỚI CÓ MÔ PHỎNG, CHƯA VIẾT VÀO APP
- Trước đó Sơn hỏi app đã theo Lucian chưa: **chưa**, chỉ giống Android ở màu và bố cục. Đã đề xuất 8 nhóm mẫu Lucian (công tắc, thanh chọn, thẻ báo, menu, danh sách, trình phát, xem ảnh và đồng hồ, kính mờ), Sơn chưa chọn số.
- Mô phỏng: https://claude.ai/artifact/Dtpbd23mGzjmLz49LHCuWN (riêng tư), nguồn ở `research/mockup-mau-icon/`.
- Màu đo từ icon: kem `#FFF3DC` (72%), san hô `#EF7168`, san hô đậm `#CD5352`, đen.
- **A, nền tối:** nền `#130D0C`, thẻ `#201716`, nút phụ `#2E211F`, viền `#483532`, chữ `#FFF3DC`, chữ phụ `#CDB9A8`, nút chính `#EF7168`, chữ bấm `#FF9086`, thư mục `#EBC994`, thanh dưới `#181110`, nền ảnh `#4A3430`, viền ô `#8A6C64`.
- **B, nền kem:** `#FFF3DC`, `#FFFCF5`, `#FBE0CC`, `#E8D5BA`, `#1A0E0C`, `#6A5247`, `#EF7168`, `#AD3634`, chữ thay tím `#8C5A17`, `#FFF9EC`, `#EBC4AE`, `#9A7F6E`; thanh tiến độ `#D9544D`; biểu tượng có viền đen như icon.
- **Khi viết:** chữ trên nút san hô phải là đen `#1A0E0C` (chữ trắng chỉ đạt 2,9:1): thêm `Palette.onAccent`, thay mọi `.white` đi cùng `accentButton`. Nút xoá dùng `#B3202C` chữ trắng. Biểu tượng phim, thư mục đổi sang loại tô đặc. Trình phát luôn nền đen. A chỉ cần đổi `Theme.swift` và chữ trên nút; B phải bỏ `preferredColorScheme(.dark)` và rà các chỗ ghi thẳng `.white`.

## 51. Mô phỏng giao diện Lucian (Sơn 29/12 09:56: "làm mô phỏng cho anh trước giao diện lucian trước đi, làm lại màu để tính tiếp"), CHƯA VIẾT VÀO APP
- Trang bấm thử được, nguồn ở `research/mockup-lucian/` (`index.html`, `app.js`). Có nút đổi màu Tối, Kem (mục 50) và Tím cũ, bảng "Chọn mẫu" 8 nhóm để đánh dấu và chép lựa chọn.
- Mẫu Lucian (MIT, giữ dòng ghi nguồn khi viết sang Swift): 1 công tắc #013, dấu chọn #014; 2 thanh chọn #039, #416; 3 thẻ báo #435; 4 menu #475, bảng dưới #336, hộp xoá #436; 5 danh sách vào từng dòng #039, về đầu trang #343; 6 trình phát #474, tua #017, thu nhỏ ném về góc #347; 7 xem ảnh #061, đồng hồ #277; 8 kính mờ theo #212, #474.
- Khi viết sang SwiftUI: lấy đúng thời gian và độ nảy trong CSS của từng mẫu; tôn trọng Reduce Motion; thêm Lucian vào màn Giới thiệu.
- Chờ Sơn chọn nhóm và màu.

## 52. Thanh địa chỉ có dấu x như Safari (Sơn 29/12 10:09, kèm hai ảnh Safari), có trong Bản 20
- `BrowserView.bar`: dấu x tròn trong ô (chỉ hiện khi đang gõ và ô có chữ) xoá hết chữ, bàn phím vẫn mở; nút tròn x bên ngoài thay chữ "Huỷ", thôi nhập và giữ nguyên trang.
- Sửa lỗi cũ: chạm vào thanh địa chỉ thì bôi đen sẵn cả dòng. Trước đó chờ `typing` nên không chạy; nay nhận ra ô bằng `keyboardType == .webSearch` (chỉ ô này dùng) rồi đặt `selectedTextRange` sau 80 mili giây.
- Sửa: chưa có lịch sử thì nền bảng gợi ý co thành vạch hẹp giữa trang (`AddressSuggestions`, thêm `maxWidth: .infinity`).
- Bài bấm thử: từ khoá `bam-dia-chi` (`BrowserTests.testAddress`). Đạt với mã `70d7d3d` (lượt 52453388611, 29/12), gồm chạm sát khiên và sát ngôi sao vẫn vào ô. Lượt 52444931777 trên máy Intel rất chậm thì hỏng ở `field.tap()` đầu tiên (ô không mở); khung của ô trong XCUITest trùm cả cái khiên nên `field.tap()` không chắc, nên chạm bằng toạ độ.

## 53. Bản 20: màu theo icon, giao diện Lucian đủ 8 nhóm, phụ đề của trang web, lọc quảng cáo mạnh hơn (29/12)
Sơn 13:24 chọn cả tám việc, màu Tối, cho phép dựng ngay khi thử đạt. Nền Kem và bộ nghe Apple để Bản 21.
**Màu:** `Theme.swift` theo bảng A của mục 50. Nút chính luôn dùng `.accentPlate(in:)` (tự đặt chữ màu mực, thắng `foregroundStyle` ở ngoài); hàm nhận màu nút thì lấy màu chữ bằng `Palette.ink(on:)`. Nút xoá `Palette.danger`.
**Thư mục mới `Sources/Look/`** (mỗi mẫu giữ dòng ghi nguồn MIT; Giới thiệu có ghi Lucian):
| File | Có gì | Mẫu |
|---|---|---|
| `Motion` | nhịp chuyển động, `LucianSwitch`, `CheckDot`, `SlideTabs`, `Wave` + `SlideIn` | #013 #014 #039 #416 |
| `Toasts` | `Toasts.shared.show(…, undo:, keep:)`, thẻ báo trên thanh dưới | #435 |
| `DeleteDialog` | `.asksToDelete(…)`, thùng rác nuốt giấy rồi mới xoá | #436 |
| `Panels` | `ActionSheet` (bảng ⋯), `MorphMenu` (nút Thêm), `TopScroll` (tên lửa về đầu trang), `.clearable` (dấu x) | #336 #475 #343 |
| `PlayerParts` | `PlayPauseIcon`, `SeekBar`, `LevelPill`, `SpeedDial` | #474 #017 #277 |
| `GlassBar` | thanh dưới kính mờ | #212 |
| `Growing` | ảnh lớn lên từ dòng vừa bấm (iOS 18 trở lên), vuốt xuống để đóng | #061 |
`MiniPlayer` viết lại theo #347: ném về góc, ném sát mép thì giấu, chừa tai kéo ra.
- **Thanh dưới:** thanh thật của iOS vẫn nằm đó nhưng trong suốt (`GlassBar.clearSystemBar`), lo chừa chỗ, bàn phím và VoiceOver; `GlassBar` vẽ đè và nhận chạm. Bấm lại tab đang mở thì về màn đầu (`TabRoot`). Dựng bằng SDK iOS 26 trở lên thì thanh thật đổi hình, phải xem lại chỗ này.
- **Thư viện:** không còn thanh tiêu đề của iOS ở màn đầu; tiêu đề, kín đáo, tìm, Thêm nằm trong trang. Mỗi file một ô riêng, nút ⋯ mở bảng việc (giữ tay vẫn mở menu cũ).
- **Xoá phim trên máy có Hoàn tác:** `LocalFiles.setAside` dời sang `vua-xoa`, hết 4,5 giây mới xoá hẳn; app tắt giữa chừng thì lần mở sau `emptyBin` dọn.
- Công tắc trong `Menu` phải giữ kiểu thường: đừng đặt `LucianSwitch` cho cả app.
- `Button` trong `ActionSheet` chạy sau khi bảng đóng 0,42 giây, nên mở hộp thoại hay màn khác từ đó được.
**Dấu x và mũi tên:** ô tìm Telegram, SubtitleCat, dán link ở Tải về, magnet, thêm link; gợi ý tìm kiếm có ↖ đưa chữ lên thanh địa chỉ.
**Phụ đề của trang web** (`WebSubtitle.swift`, `CaptureScript`, `BrowserTab.tookSubtitle`): bắt thẻ `<track>`, file .vtt/.srt/.ass trang tự tải, và luồng `SUBTITLES` trong HLS (ghép các mẩu, tính `X-TIMESTAMP-MAP`). Bỏ ảnh xem trước (`#xywh`), bỏ nhóm file đánh số không nhãn. Xem ngay thì nằm ở "File phụ đề rời", tiếng Việt tự bật; Tải về thì cất vào "Phu de" với tên phim. `PlayItem.subs`. Chưa làm: phụ đề chữ nằm sẵn trong hình, phụ đề trang giữ trong JSON riêng.
**Bộ lọc:** `FilterIncludes` ghép `!#include` và hiểu `!#if`; `AdBlocker.format` = 3 nên lần đầu mở trình duyệt tự tải lại. Từ 77.743 lên 93.197 quy tắc, WebKit từ chối 0.
**Bài thử mới:** `bam-moi` (`LookTests`, có `-the-dung YES` cho thẻ báo đứng lâu), "phụ đề trang web", "bộ lọc uBlock", "xoá phim rồi hoàn tác".
**Đã đạt trên giả lập iOS 26.2** (mã cuối, 29/12): `bam-moi`, `bam-phat`, `bam-thu-vien`, `bam-dia-chi`, `bam-chat`, năm bảng "mở bảng", bộ lọc, HLS, phụ đề trang web.
**Bài học:**
- Hàm có hai closure tuỳ chọn mà gọi bằng closure ở đuôi thì Swift gán vào tham số **cuối**: `Toasts.show(…) { }` từng rơi vào `keep`, thẻ báo tắt là tự huỷ việc vừa làm. `undo` nay đứng cuối.
- XCUITest báo nút ⋯ của trình phát (`Menu`) "không bấm được" dù chạm vẫn mở: chạm bằng toạ độ. Tham số `-giu-nut YES` giữ nút trình phát, `-the-dung YES` giữ thẻ báo (chỉ bản Debug).
**Chưa thử được, phải nhờ máy thật (iOS 27):** độ mượt và rung, thanh kính trên iOS 27, bảng ⋯ và Tải về với phim PikPak, NAS, Telegram thật, phụ đề trên trang phim thật, bộ lọc mới có ẩn nhầm trang nào không, xoay ngang trong trình duyệt.

## 54. Số đo Bản 20 trên máy thật (Sơn 29/12 18:33) và câu hỏi "sao dịch khác app PikPak" (18:35)
**Số đo:** chữ đầu 5,4 giây (Bản 18: 27 giây); chữ về sớm hơn lời nói 5,9 giây (giữa), chậm nhất trễ 1,1 giây; 18 tin, 122 mảnh đều là bản dịch có giờ, theo giờ phim. Sơn: "Tốc độ hiện chữ cũng nhanh". **Còn chậm ở lúc mở:** xin được chỗ gửi ở 0,5 giây nhưng 4,8 giây mới gửi khúc tiếng đầu.
**Nguyên nhân (suy từ mã, chưa đo trên máy thật):** phim MP4 thì `SoundCuts` cắt riêng phần tiếng; khúc đầu xin 256 KB tiếng (khoảng 16 giây), nằm rải trong tối đa 4 MB phim, tải xong hết mới ra tiếng.
**Đã sửa:** `Cut.size`: khúc đầu 16 KB, các khúc sau gấp đôi; `--network-caching` 300 khi tiếng lấy từ máy chủ trong máy. Bài thử "tiếng MP4 qua mạng chậm ra nhanh" (phim 4 Mb/s, mạng 10 Mb/s): tiếng đầu 0,9 giây. Phim MKV không đi đường này nên không nhanh hơn.
**Vì sao lời dịch khác app PikPak:** đã rà, app không gọi Gemini/Groq và không sửa chữ ở kiểu này, chỉ chia dòng khi câu dài. Khác biệt có thể đến từ: (1) tiếng gửi đi: mình lấy tiếng của bản nhỏ PikPak đổi sẵn (`smallLink`) và `media_id` của bản đó; app PikPak gửi tiếng đang phát, chưa rõ là bản nào; (2) chỗ bắt đầu và cách cắt khúc khác nhau thì máy chủ dịch trực tiếp ra câu khác nhau; app iOS có "voice model" có thể để tự cắt câu; (3) tiếng đích trong app PikPak có đang để tiếng Việt không (ảnh 07:17 là English); (4) app PikPak bản mới có thể xin loại máy khác `default_v1.0` (mới đọc bản Android 2.7.1). **Chưa kiểm được cái nào.**
**Số đo mới:** ghi "bản gốc / bản nhỏ", loại file, cỡ và thời gian khúc đầu, lúc VLC ra tiếng, tên các mục máy chủ trả về và loại máy nếu nó có nói. Không ghi lời phim, mã phim, địa chỉ.

## 55. Thẻ nhỏ trong trình phát và kính thật (29/12 20:16–20:19, Sơn duyệt 20:54, có trong Bản 21)
**Sơn 20:16:** bảng Phụ đề xổ ra che cả màn khi cầm dọc, muốn như Android. Đã vẽ mô phỏng: thẻ 284 điểm bung dưới nút, trang đầu 6 dòng (Tắt; PikPak nghe và dịch; Máy nghe rồi dịch; File phụ đề ›; Chỉnh chữ ›; Thêm ›). Bộ nghe, PikPak nghe rồi app dịch, phim nói tiếng Việt, số đo, công tắc dịch, hiện tiếng gốc, bảng tên riêng nằm trong "Thêm". Đề xuất đổi cả năm bảng kia (Tốc độ, Khung hình, Âm thanh, Chương, Hẹn giờ).
**Sơn 20:19 (video Bản 20):** thanh dưới "chưa thể hiện rõ liquid". Đúng: `GlassBar` là `.ultraThinMaterial` phủ thêm 50% nâu tối. **Lỗi thấy trong video:** đổi từ tab cuối về tab đầu, ô hồng trượt lố ra ngoài mép thanh (`Motion.spring` không bị chặn).
**Nháp ở nhánh `thu-kinh`** (chưa vào `main`): dựng bằng Xcode 26 (`xcode-select` trong `thu.yml`), `Look/Liquid.swift` (`Liquid.isReal`, `.liquid(shape)`; dựng bằng Xcode 16 hay máy iOS 17, 18 thì về kính mờ), iOS 26 trở lên thì dùng thẳng thanh của iOS và bỏ `GlassBar`. Lượt 52529565659 đạt: biên dịch được bằng SDK 26, kéo ngón tay trên thanh đổi tab được. Màn `--kinh` (Debug) là mẫu nút trình phát và thẻ phụ đề.
- Nền app gần đen nên kính trên thanh dưới khó thấy; trên phim thì thấy rõ.
- Đưa vào thật thì phải: đổi Xcode trong cả `build.yml`, soi lại mọi màn (SDK 26 đổi hình thanh trên, bảng, menu), chạy lại các bài thử. Chưa làm. Video quay giả lập nằm trong artifact, phiên này không tải được (mạng chặn chỗ chứa).

## 56. Bản 21: bảy việc Sơn chọn 29/12 20:54 ("1-2-3-4-5-9-10"), đã dựng 30/12 00:38
1. **PikPak ra chữ sớm hơn, số đo chi tiết:** mục 54.
2. **"Nghe từ bản gốc"** (thẻ Phụ đề → Thêm; `Options.sendsOriginal`, `Catalog.sound(original:)`): gửi PikPak tiếng của phim gốc thay cho bản nhỏ. Hai nguồn cất câu riêng (tên phim thêm `|goc`) nên bật tắt là so được. Chỉ áp cho hai kiểu PikPak.
3. **Nền Tối, Kem, Theo iPhone** (Cài đặt → Giao diện; `Look/Appearance.swift`, khoá `look.scheme`, có sẵn là Tối): `Palette` nay là màu động (`night`, `day`), đổi bằng `overrideUserInterfaceStyle` của cửa sổ; đã bỏ `UIUserInterfaceStyle` trong Info. Trình phát, khung thu nhỏ, xem ảnh luôn tối (`preferredColorScheme(.dark)`). Bóng đổ dùng `Palette.shade`. Chế độ đọc đổi màu theo nền. Màn chờ lúc mở app vẫn nền tối.
4. **Màn hình khoá, tai nghe** (`Player/NowPlaying.swift`): tên phim, giờ, dừng, phát, tua 10 giây, kéo giờ. Khoá máy thì phim dừng như cũ; bấm phát trên màn hình khoá thì chỉ nghe tiếng (tắt rãnh hình, mở máy lại thì trả hình). Rút tai nghe là dừng phim. Đang Kín đáo thì chỉ ghi "readerPM". Hết phim lúc khoá máy thì không tự sang tập kế.
5. **Lặp một đoạn** (⋯ → Lặp một đoạn; `PlayerModel.loop`): đầu là chỗ đang xem, bấm "Đặt cuối" thì lặp; bấm lại Đầu, Cuối để dời; × để thôi.
9. **Thẻ nhỏ** (`Look/PopCard.swift`: `PopCard`, `PopRow`, `PopLine`; `Subtitles/SubtitlePanel.swift` nhiều trang): mọi bảng bung từ đúng nút (`PanelSpots`, `.spot(_:)`), nút ở trên mở xuống, nút ở dưới mở lên. `AISubtitleRows` đã gộp vào `SubtitlePanel`.
10. **Kính thật** (`Look/Liquid.swift`: `.liquid(shape, touch:, tint:)`, `GlassGroup`): thanh dưới là thanh của iOS, nút trình phát, thẻ, bảng chờ. Máy iOS 17, 18 vẫn dùng `GlassBar` và kính mờ. Sửa luôn ô hồng trượt lố của `GlassBar`.
**Đã đạt trên giả lập iOS 26.2:** mười hai bảng "mở bảng" (tối), 23 màn "nền kem", `bam-moi` với nền kem (sáu trên bảy bài; bài trình phát hỏng do bài thử bấm nhầm nút ⋯ cũng tên "Thêm", đã sửa bài), "màn hình khoá và lặp đoạn" (lặp 4 lần trong 14 giây, lố 0 ms).
**Chưa thử được, phải nhờ máy thật:** màn hình khoá và tai nghe thật, nghe tiếng lúc khoá máy rồi mở lại có hình, độ mượt của kính, "Nghe từ bản gốc" với PikPak thật, máy iOS 17, 18.
**Từ khoá bài thử mới:** "nền kem", "màn hình khoá", "máy thật" (dịch thử cho iPhone, không phát hành); thêm chữ `kem` vào các bài `bam-…` thì bấm thử trên nền kem.
**Sửa thêm trước khi dựng:** `Look/Asks.swift` (`.asksFirst(…)`): iOS 26 đổi `confirmationDialog` thành bong bóng ở xa chỗ bấm và mất nút Huỷ, nên máy đó dùng hộp thoại giữa màn. Đừng đặt tên hàm View trùng biến của màn dùng nó: `.asks` trùng `@State asks` ở `TelegramSettings` làm trình dịch sập, không báo dòng lỗi. Dải dưới trình duyệt theo màu nền. Menu ⋯ của trình duyệt trên iOS 26 dài thì phải cuộn.
**Kiểm cuối (giả lập iOS 26.2):** `bam-phat`, `bam-thu-vien`, `bam-web`, `bam-chat`, mười hai bảng "mở bảng", dịch thử cho iPhone thật: đều đạt.
**Nhờ Sơn thử theo thứ tự:** (1) thanh dưới, kéo ngang; (2) thẻ phụ đề cầm dọc và cầm ngang; (3) PikPak nghe và dịch, rồi bật "Nghe từ bản gốc", chép số đo; (4) khoá máy, phát từ màn hình khoá, mở lại; tai nghe; (5) lặp một đoạn; (6) nền Kem; (7) trình duyệt, xoá file, hộp hỏi.

## 57. Số đo Bản 21 trên máy thật (Sơn 30/12 09:19, 09:21)
**Số đo (bật "Nghe từ bản gốc"):** mở được tiếng 6,9 giây; khúc tiếng đầu 120 KB trong 0,2 giây (chỗ sửa ở mục 54 ăn rồi); máy chủ trả chữ 8,4 giây; chữ đầu lên hình 14,6 giây (câu đầu nằm ở giây 237, phim bắt đầu 235). Sau đó chữ sớm hơn lời nói 12,8 giây (giữa), không câu nào trễ. **Sơn:** nghe từ bản gốc thì chữ ra nhanh hơn bản nhỏ. Chưa nói lời dịch có giống app PikPak hơn không.
**Loại máy:** máy chủ chỉ nói `default_v1.0`, không nói bộ nghe hay bộ dịch nào. Mảnh chữ có mục `speaker` (người nói), app chưa dùng.
**Hai chỗ chậm:** (1) 6,9 giây trước khi có tiếng: hỏi link PikPak rồi tải mục lục (`moov`) của phim, chưa rõ mỗi việc bao nhiêu. (2) Từ lúc có chữ tới lúc hiện 6,2 giây: phim đứng chờ đủ 2,5 giây chữ, rồi chạy 2 giây mới tới câu đầu.
**Đã sửa (đạt trên giả lập, lượt 52662196650):** dùng lại file trình phát vừa hỏi (`Catalog.recentFile`; xin lại trong 30 giây thì hỏi mới vì link có thể hỏng); mục lục nặng hơn 512 KB xin bốn khúc cùng lúc (`MP4Index.gather`); xin chỗ gửi cùng lúc với mở tiếng (`OnceVoice`); có câu đầu là cho phim chạy (`HeardFilm.hasWords`). Số đo thêm: hỏi link, mục lục bao nhiêu KB trong bao lâu, lúc phim chạy tiếp.
**Để ý, chưa đổi:** phim MP4 đọc qua `SoundCuts` nên địa chỉ là 127.0.0.1, không có `g=`, `media_id` gửi lên luôn là mã bản gốc, kể cả khi lấy tiếng bản nhỏ. Android gửi mã của link đang phát.
**Sơn 10:46 (số đo thứ hai, bản gốc):** lời dịch "về cơ bản cũng giống nhau" nhưng app PikPak văn phong tự nhiên hơn. Lượt này mở tiếng 1,1 giây; 14,9 giây mới gửi tiếng là vì phim đã có sẵn chữ tới giây 36 từ lần xem trước, app chỉ gửi trước phim 15 giây (đúng thiết kế); chữ sớm hơn lời nói 9,1 giây.
**Vì sao văn phong khác: CHƯA BIẾT.** Lời gửi lên của mình giống PikPak Android 2.7.1; app PikPak iOS mới hơn có thể gửi thêm mục mà mình chưa thấy. Đừng đoán mục lạ rồi gửi. Hướng đang bàn: (a) dùng kiểu có sẵn "PikPak nghe, app dịch" (có lời gốc, Gemini dịch theo ngữ cảnh); (b) để Gemini chuốt lại câu tiếng Việt của PikPak trong khoảng 9 giây đi trước, câu cũ hiện trước, câu mới thay vào khi kịp; (c) số đo ghi thêm giá trị `name` của chỗ gửi.
**Sơn 10:55 chốt:** không làm (a), (b); chỉ làm (c) và tìm cách cho khớp bản dịch của PikPak nhất. Sơn sẽ thử trên bản Android.
**So cách gửi (iOS, `AiSubtitle.java`, PikPak Android 2.7.1):** lời chào giống hệt, chỉ khác `media_id` (iOS gửi mã bản gốc cho mọi phim MP4). Đã sửa: `SoundReader.copy` giữ `g=` của link gốc. "Nghe từ bản gốc" nay bật sẵn.
**Manh mối đáng theo nhất, CHƯA KIỂM:** chỗ gửi trả về `source_language` và `source_language_detection`; bảng của PikPak iOS hiện "(tiếng phim) >> English" và tải voice model vài chục MB ở đúng chỗ tiếng phim. Có thể app PikPak tự dò tiếng phim trên máy rồi báo cho máy chủ, còn mình để máy chủ tự đoán (`enable_language_identification`). Chưa biết tên mục phải gửi nên chưa gửi gì thêm.
**Số đo mới (c):** `PikPakTrace.node` ghi giá trị `name`, `source_language`, `source_language_detection`; địa chỉ và mã dài chỉ ghi "có".
**Sơn thử trên Android (30/12 11:51, hai video cùng một đoạn phim):** readerPM Android và app PikPak Android ra **cùng một lời, từng chữ một** (khoảng 20 câu nối nhau, trùng cả chỗ máy chủ viết dính chữ như "đâyấy", "nọấy"). Vậy giao thức `default_v1.0` và lời chào hiện tại lấy được đúng bản dịch của PikPak; không cần gửi thêm mục về tiếng gốc để có cùng lời ở đoạn này. PikPak hiện mỗi tin một dòng; readerPM Android có lúc ghép hai tin thành một dòng và thiếu dấu cách ("này,người").
**Còn phải biết:** iPhone ra lời gì ở đúng đoạn đó. Hai số đo của iPhone khác nhau rõ: 09:19 có 14 tin thành 14 dòng (mỗi tin trọn câu, chữ về sau 1,6 giây, giống phim đã có người nghe); 10:46 có 97 tin ghép thành 34 dòng (tin lẻ, về sau 5,9 giây, giống máy chủ đang dịch trực tiếp). Phỏng đoán: phim chưa ai nghe thì mỗi lần dịch ra hơi khác. Chờ Sơn quay iPhone cùng đoạn.

## 58. PikPak iPhone không cùng máy với PikPak Android (Sơn 30/12 12:27, video cùng đoạn phim với mục 57)
**Thấy trong video:** PikPak iOS ra lời khác hẳn PikPak Android và readerPM Android: chia câu khác, cuối câu không có dấu chấm, câu đầy đủ hơn nhưng có câu lệch nghĩa. readerPM iOS dùng máy chủ của bản Android nên không thể giống PikPak iOS.
**Giả thuyết, CHƯA KIỂM:** PikPak iOS nghe và dịch trên máy: bảng của nó tải "voice model" và tải cả hai đầu ("Downloading... >> English"), giống bộ nghe `SpeechTranscriber` và bộ dịch `Translation` của Apple. Trái với giả thuyết: Sơn báo app PikPak nặng thêm vài chục MB, mà mô hình của Apple do hệ thống giữ chung. Cách kiểm: Cài đặt iPhone, Ứng dụng, Dịch, xem ngôn ngữ đã tải; hoặc bật chế độ máy bay với phim đã tải trong PikPak.
**Đang bàn cho Bản 22:** thêm bộ nghe và bộ dịch của Apple vào readerPM (nay dựng bằng Xcode 26 nên làm được). `SpeechTranscriber` có tiếng Nhật, Trung, Hàn, Anh, Quảng Đông; không chạy trên giả lập, phải thử trên máy Sơn. `TranslationSession(installedSource:target:)` dùng được từ iOS 26. Không tốn hạn mức PikPak hay lượt Gemini, dùng được cho mọi nguồn phim.

## 59. "iPhone nghe và dịch" bằng bộ có sẵn của Apple (Sơn 30/12 12:31, có trong Bản 22)
**File mới:** `Speech/AppleEar.swift` (bộ nghe, ghép dòng, nhật ký `AppleTrace`), `Subtitles/AppleTranslate.swift` (bộ dịch và chỗ mở bảng tải gói dịch của iOS). Chỉ hiện từ iOS 26.
**Hai kiểu mới của `HeardFilm.Kind`:** `appleVi` (nghe và dịch đều bằng iPhone, dòng riêng ở trang đầu thẻ Phụ đề) và `apple` (chỉ nghe, dịch bằng Gemini hoặc Groq, nằm trong "Máy nghe bằng").
**Bộ nghe:** `SpeechTranscriber` lấy tiếng từ `SoundReader` như mọi bộ khác, giờ tính theo mẫu tiếng để các khúc nối khít. Mô hình tải qua `AssetInventory`, phần trăm hiện ở dòng trạng thái. Nghe chậm hơn mạng quá 60 giây thì dừng đọc. **Không tự nhận ra tiếng:** nhớ tiếng chọn lần gần nhất (`ai.appleTieng`, đầu tiên là tiếng Nhật), đổi ở Thêm → Phim đang nói. Bộ nghe đòi quyền nhận dạng giọng nói thì xin một lần rồi nghe lại.
**Bộ dịch:** `TranslationSession(installedSource:target:)`, dịch từng câu, không đọc câu trước. Chưa có gói dịch thì mở bảng tải của iOS (`prepareTranslation` qua `translationTask`, gắn ở màn trình phát).
**Kiểm trên giả lập iOS 26.2:** ghép dòng đúng; giả lập không có bộ nghe và bộ dịch thì báo rõ, không treo; mười hai bảng mở được; PikPak dịch, đọc trước tiếng, tiếng MP4 (1,0 giây trên macos-15) đạt. Bài "tiếng MP4" trên máy Intel hỏng (2,9 và 3,3 giây so với mốc 2,5) chỉ vì máy chậm.
**CHƯA THỬ ĐƯỢC, chỉ có trên máy thật:** nghe ra chữ, giờ của chữ, tốc độ, tải mô hình và gói dịch, chất lượng dịch, có giống PikPak iOS không.
**Nhờ Sơn thử theo thứ tự:** (1) đúng đoạn phim trong video 12:27, thẻ Phụ đề → iPhone nghe và dịch, có bảng tải của Apple thì bấm tải; (2) so với PikPak iPhone; (3) Thêm → Chép số đo, gửi lại; (4) tua xa rồi xem chữ có ra tiếp và đúng giờ không; (5) PikPak nghe và dịch, chép số đo (có tên máy dịch và tiếng phim); (6) phim nói tiếng khác: Thêm → Phim đang nói.
**Đọc thử gói PikPak iOS 2.0.1 (Sơn gửi 30/12 14:44):** bản này trước khi có phụ đề AI (App Store ghi từ 2.3.0), không gắn `Speech`, `Translation`, `CoreML` hay bộ nghe nào. Trình phát chung của họ đã có sẵn chỗ cho phụ đề AI: lấy tiếng phim, cắt đoạn theo chỗ im lặng (dài nhất, ngắn nhất, ngưỡng, độ im đều chỉnh được), đưa ra cho app, app trả chữ vào; chỗ dành cho bộ nghe trong trình phát còn để trống. Chưa kết luận được bản mới dùng bộ nghe nào; cần gói từ 2.3.0 trở lên, chỉ cần danh sách thư viện của app chính và `Frameworks`.

## 60. Sơn thử Bản 22 (30/12 15:18, video cùng đoạn phim với mục 58)
**"iPhone nghe và dịch" CHẠY ĐƯỢC trên iPhone 15 Pro, iOS 27:** ra chữ đều, đúng chỗ. Chưa có số đo.
**Lời khác hẳn PikPak iOS** ở cùng đoạn phim (chia câu, từ dùng, có câu PikPak nghe ra mà Apple nghe hụt). Vậy PikPak iOS gần như chắc không dùng cặp nghe và dịch này của Apple. Bộ nghe của nó là gì vẫn chưa biết (gói 2.0.1 quá cũ, xem cuối mục 59).
**Chất lượng:** bộ nghe Apple khá, bộ dịch Apple yếu ở câu cụt, nhiều câu sai nghĩa. Hướng nên bàn: iPhone nghe, Gemini dịch, không cần tải SenseVoice.
**Lỗi thấy trong video, đã sửa:** câu bị cắt giữa từ, mất chữ đơn ở chỗ nối hai khúc nghe. `AppleSpeech.Joiner` giữ câu dở chờ khúc sau, chỉ cắt ở đầu từ (`NLTokenizer`), câu dở chưa tính là đã nghe.
**SubtitleCat:** ô tìm điền cả tên file nên không ra kết quả; nay có mã phim thì chỉ điền mã (`SubtitleCat.words`), như Android.
**Kiểm trên giả lập:** lượt 52711416776 (iPhone nghe, mã phim, SubtitleCat, PikPak dịch) đạt.

## 61. TinyASR như bản Android (Sơn 30/12 15:53: "Bên android mới thêm tiny, kiểm tra xem bản mình có cần thêm gì thì sửa 1 thể")
**Đối chiếu Android tới `c18a5ca` (bản thử `3c6c090`, mục 15ca–15cf bên đó):** các việc còn lại của bản thử đó (tai nghe và màn hình khoá, phụ đề trang web, lặp đoạn, bộ lọc ghép file con, nút x) là chép từ iPhone sang, bên này đã có. Thiếu hai thứ: TinyASR, và dấu cách khi PikPak nối hai khúc ("này,người").
**Dựng:** `scripts/tinyasr.sh` (chạy sau `python.sh`), Rust, ghim commit `c2e03f2`, cùng miếng vá bộ dò giọng như Android, ra `Vendor/TinyAsr.xcframework` (thư viện tĩnh, iPhone + giả lập). Có cache trên Actions.
**Mô hình:** 5 gói `tinyasr-*` trên `asr-models`, mỗi gói khoảng 40–45 MB kèm phần nhận tiếng (`lid.bin`) và Silero. Mã băm lấy theo `ModelPack.java`.
**Mã:** `Speech/TinyEars.swift` (`TinyRecognizer`, `TinyLanguage`, `FilmTally`), kiểu `HeardFilm.Kind.tiny`. Chưa biết tiếng phim thì câu nằm chờ trong `Hearer.held`, chốt tiếng xong nghe bù, không mất câu; phần đang chờ chưa tính là đã nghe. Nhận ra tiếng chưa có gói: đổi sang bộ đã tải nghe được, không có thì báo tên gói cần tải. Bảng tên riêng của phim đưa vào cho nó viết đúng.
**"Máy nghe rồi dịch" (`PickedEar.first`):** chọn TinyASR thì chạy thẳng bằng TinyASR; chọn iPhone mà chưa tải SenseVoice thì chạy thẳng bằng bộ nghe iPhone rồi Gemini hoặc Groq dịch.
**Kiểm:** giả lập macos-15 lượt 52716329528: tải đủ 11 mô hình, TinyASR nghe Nhật và Việt đúng tiếng, đúng chữ chính, các bộ cũ vẫn đạt, mười hai bảng mở được. Dịch cho iPhone thật và "PikPak dịch": lượt 52719726366 đạt.
**CHƯA thử:** trên iPhone thật (tốc độ, nóng máy, độ đúng với phim thật).
**Câu tiếng Nhật dài hơn (Sơn nhắc 17:26; Android `2d5c7d8`, mục 15ch bên đó):** TinyASR và Cohere Nano cắt câu tối đa 15 giây thay vì 4 (`SpeechEngine.wantsShort`). SenseVoice, Haas-ja, Moonshine giữ 4 giây. Số đo của Android (chữ sai, 4 → 15 giây, sạch): TinyASR 9,1 → 6,1%, Nano 8,7 → 7,2%, Haas-ja 5,3 → 8,2%. Phim đã nghe bằng hai bộ này phải nghe lại mới thấy khác. Đã đối chiếu Android tới `f7c1d43`. Android bỏ phần màn hình khoá theo ý Sơn; bản iPhone giữ, vì Sơn chưa nói gì về bản iPhone.

## 62. Bộ nghe iPhone: mọi tiếng máy hỗ trợ (Sơn 30/12 18:36: "Bản nghe của iphone anh thấy có nhiều ngôn ngữ khác nữa đấy")
Trước đây mã tự giới hạn năm tiếng. Nay `AppleSpeech.load` hỏi iOS lúc mở app: `SpeechTranscriber.supportedLocales` trước, tiếng nào không có thì `DictationTranscriber` (bộ đọc chính tả, nhiều tiếng hơn, kém đúng hơn). Danh sách hiện ở Thêm → Phim đang nói, và có trong "Chép số đo". Đầy chỗ giữ tiếng của iOS thì trả bớt tiếng cũ (`AssetInventory.release`). Chỉ iPhone thật mới cho biết danh sách đúng; các nguồn trên mạng nói khác nhau. Đã dịch được cho iPhone thật và thử thẻ trên giả lập (lượt 52741906563).
**iOS im lặng:** trên giả lập, bộ đọc chính tả báo có 22 tiếng (thêm Việt, Ả Rập, Bồ Đào Nha, Đan Mạch, Do Thái, Đức, Hà Lan, Ý, Mã Lai, Na Uy, Nga, Phần Lan, Pháp, Tây Ban Nha, Thái, Thổ Nhĩ Kỳ, Thuỵ Điển) nhưng tải mô hình thì đứng mãi, không báo lỗi. Đã thêm bộ canh: chờ iOS quá 45 giây không nhúc nhích thì báo lỗi rõ. Lượt 52744507630 đạt.

## 63. Dòng "iPhone nghe, Gemini dịch" (Sơn 30/12 19:52 hỏi đã có chưa)
Trước đó phải vào Máy nghe bằng → iPhone. Nay có dòng riêng ở trang đầu thẻ Phụ đề (kiểu `apple`), tên đổi theo bộ dịch đứng trước mà có khoá (Gemini hoặc Groq). Không cần SenseVoice. Mở lại phim thì giữ đúng kiểu đã dùng (`HeardFilm.known`). Thẻ mở đúng trên giả lập (lượt 52753932910).
**Bộ đọc chính tả trên giả lập:** tải được mô hình tiếng Nhật, mở được, nhận tiếng phim, nhưng không trả chữ nào (hai lượt; tài liệu mẫu của Apple cũng ghi phần nghe không chạy trên giả lập). Vì vậy các tiếng chỉ có ở bộ này (Nga, Thái, Việt…) **chưa thử được**, phải chờ máy thật. Bộ nghe mới thì Sơn đã chạy được ở Bản 22.
**Bổ sung 30/12 21:25:** lượt 52765395694 (macos-15) bộ đọc chính tả của Apple **ra chữ đúng cả ba câu tiếng Nhật** trên giả lập; hai lượt trước không ra chữ là do máy chậm hoặc mô hình vừa tải. Dịch cho iPhone thật đạt. Sơn hỏi vì sao Moonshine chỉ có tiếng Nhật: Android có thêm Hàn (72 MB), Trung và Việt (141 MB); bên này chưa thêm vì TinyASR đã nghe ba tiếng đó, nhẹ hơn. Theo bảng của tác giả TinyASR, riêng tiếng Nhật Moonshine sai ít hơn (5,56% so với 12,36%, không rõ cỡ mô hình), nên đừng khuyên Sơn bỏ Moonshine tiếng Nhật khi chưa so trên phim thật.

## 64. Danh sách cho Bản 24 (Sơn 30/12 22:22: "ghi vào những cái mình cần để build bản sau"). CHƯA VIẾT
**1. Báo và cập nhật mô hình (Sơn yêu cầu).** Hai app cùng tải từ release `asr-models` của `readerPM-Public-APK`. Tới `a913ee5` bên Android mới dò bản mới bằng tay (15cl), chưa có mã báo cập nhật. Đề xuất: một file danh sách chung `mo-hinh.json` đặt ngay trên `asr-models`, hai app cùng đọc.
- Mỗi mô hình một mục: `id`, `ban` (số bản), tên hiện, ghi chú có gì mới, các file (tên trên release, tên trên máy, cỡ, cỡ khi nén, SHA-256), `kieu` (cách mở, ví dụ `haas-1.5`), độ dài câu tối đa.
- App hỏi file này mỗi ngày một lần khi mở. Có bản cao hơn bản trên máy thì hiện dấu ở Cài đặt › Phụ đề › Mô hình nghe và nút Cập nhật; không tự tải.
- `kieu` mà app chưa biết: vẫn báo có bản mới, ghi "cần lên bản app mới". Nhờ vậy đổi mô hình cùng kiểu thì khỏi dựng lại app, đổi kiểu mới thì biết để đưa sang.
- Tải bản mới vào thư mục riêng, kiểm SHA-256 xong mới thay bản cũ. Không đọc được danh sách thì dùng số liệu có sẵn trong app như bây giờ.
- Tên file trên release phải có số bản (`haas-ja-1.5-…`), đừng ghi đè file cũ: app bản cũ kiểm SHA sẽ hỏng.
- Phiên Android là bên đưa file lên release nên cũng là bên ghi `mo-hinh.json`. Phiên này không có quyền sửa kho đó.
**2. Haas-ja v1.5 (Sơn yêu cầu, đã kiểm: có thật).** Third Intelligence, 18/12/2026, Apache-2.0. Tác giả đo: sai 5,11% so với 6,00% của v1.0, dấu câu tốt hơn, chịu ồn tốt hơn. Bản cho sherpa-onnx: int8 529 MB, int4 345 MB (v1.0: 629 MB như app hiện). Android đo thử (15cl): câu dài hội thoại v1.0 11,5 · v1.5 int8 10,5 · v1.5 int4 8,8 · Nano 11,4.
- Phải làm: bọc lại bộ giải mã (đầu vào `mode`) bằng `tools/tests/tinyasr/wrap15.py` của Android cho sherpa 2.0.4; encoder đi kèm file `.weights` cùng thư mục, đúng tên; câu tối đa 15 giây thay vì 4 (`wantsShort`); thử int4 trên iOS xem ONNX Runtime có đủ phép tính, đo RAM. File phải được đưa lên `asr-models` trước.
**3. TinyASR sót chữ ở phim Nhật (thấy khi đọc Android 15cj, 15ck; Bản 23 ĐANG BỊ).** Phim thật của Sơn, mốc là Cohere Nano: kiểu cắt 15 giây như Bản 23 chỉ được 47% số chữ. Android thêm `TalkCut` (nghe cả câu và từng mẩu 1,2–3 giây, lấy bản nhiều chữ hơn 15%) được 72%, vẫn kém Nano. Chép `TalkCut.java` + `AutoSub.hearTalk` sang, đổi khoá cất để tự nghe lại.
**4. Nút "Lưu phụ đề hiện có"** (Android 15ci): lưu phụ đề AI ra file .srt lúc đang nghe dở, gồm bản gốc và bản dịch. Tiện để so hai bộ nghe. Sơn chưa chọn cho iPhone.
**Để dành từ trước:** quét cả kho PikPak, chọn thư mục tải về và giới hạn bộ nhớ tạm, gom menu ⋯ trình duyệt, Moonshine Hàn, Trung, Việt.

## 65. Bản 24: Haas-ja 1.5, báo bản mới của mô hình, TinyASR nghe từng mẩu, lưu phụ đề (Sơn 30/12 22:49)
Đối chiếu Android tới `17fb65c` (15ci–15cm bên đó). **Thay đề xuất ở mục 64:** Android đã làm danh sách chung theo mẫu riêng, tên `models.json` (`docs/MO-HINH.md` bên đó); bên này theo đúng mẫu ấy.
**Haas-ja 1.5:** `SpeechModel.own` có hai bản (số 2 v1.5, số 1 v1.0). v1.5 ở thư mục con `models/haas/v1.5`, tải 320 MB, trên máy 377 MB, encoder 4 bit gọi file `.weights` cạnh nó. Câu tối đa 15 giây; v1.0 vẫn 4 giây. Máy còn v1.0 thì dùng tiếp tới khi bấm Cập nhật.
**Chọn Haas-ja hay Moonshine thì nghe luôn như tiếng Nhật** (`PickedEar.first`), không cần SenseVoice, như Android.
**`Speech/ModelNews.swift`:** đọc `models.json` lúc mở app và mở màn Mô hình nghe, cách nhau ít nhất 12 giờ. Bản cùng bộ tên file thì hiện nút Cập nhật; khác tên file (kiểu mới) hoặc `ios` lớn hơn số bản app thì chỉ báo "cần lên bản app mới". `app` trong danh sách là số bản Android, bên này bỏ qua. Tải xong, đúng SHA-256 mới xoá bản cũ; đang tải vẫn nghe được bằng bản cũ (`editions`).
**TinyASR tiếng Nhật:** `TalkCut` chép từ Android. Phim đã nghe bằng TinyASR hay Haas-ja 1.0 tự nghe lại (đổi khoá cất trong `HeardFilm.file`).
**Lưu phụ đề hiện có:** Thêm → Lưu phụ đề hiện có, ghi `MÃ[.dang-do].bộ-nghe.goc.srt` và `.vi.srt` vào thư mục Phu de; file `.dang-do.` không tự mở theo phim.
**Kiểm (macos-15, lượt 52785951197):** cập nhật từ v1.0 giả lên v1.5 thật, đọc danh sách chung thật, từ chối mục sai; Haas-ja 1.5 nghe đúng cả ba câu, app dùng 473 MB RAM trên giả lập; các bộ nghe khác vẫn đạt; mười hai bảng mở được.
**CHƯA thử:** trên iPhone thật; phim thật; danh sách chung hiện đang trống nên nút Cập nhật mới thử với Haas-ja 1.0 → 1.5.

## 66. Danh sách mô hình chung đã có BKAI (31/12 14:49, Sơn hỏi "bên này có cập nhật model như bên android không")
Có, từ Bản 24. Danh sách nay có gói `vi` bản 2 "BKAI" (Android 15cs); mã và tên file khớp bên này nên không phải dựng app. Lượt 52926389197 (macos-15): đọc danh sách thật rồi tải và nghe tiếng Việt đúng ba câu. Máy chưa tải Zipformer thì bấm Tải là lấy thẳng BKAI, nhưng thẻ vẫn ghi "Zipformer tiếng Việt" cho tới khi tải xong.
**Đối chiếu Android tới `a2bb5bb`, bên này chưa có (Sơn chưa chọn, để Bản 25):** (1) nút "Kiểm tra bản mới" hỏi ngay, vì app chỉ hỏi 12 giờ một lần; thẻ chưa tải ghi rõ tên bản sẽ tải; tên BKAI trong Giới thiệu (giấy phép CC BY-NC 4.0 bắt ghi tên). (2) `LineCut.java` (15cq mục 4): câu Nhật, Trung, Hàn không dấu thì cắt ở hết cụm từ, giờ từng dòng theo chỗ có tiếng nói; phải xem `SpeechText.cues` bên này có cắt giữa từ như `AutoSub.split` cũ không.
**Sơn 31/12 15:03 (ảnh màn Mô hình nghe): "A ko thấy gì".** Bản 24 chỉ hỏi danh sách khi đã cũ quá 12 giờ, máy anh hỏi trước lúc BKAI lên kho (13:46). **Đã sửa việc (1) ở trên, chưa dựng:** mở màn Mô hình nghe là hỏi ngay (`ModelNews.check(now: true)`), có nút "Kiểm tra bản mới" và dòng kết quả, mất mạng thì báo; thẻ chưa tải ghi tên bản sẽ tải; BKAI có trong Giới thiệu. Lúc mở app vẫn 12 giờ một lần. Lượt 52928146802 đạt (bản tiếng Việt sẽ tải là BKAI, 23 màn nền kem, dịch cho iPhone thật). Còn việc (2) `LineCut`, Sơn chưa chọn.

## 67. Gom việc của Android cho Bản 25 (Sơn 31/12 15:26: "Kiểm tra bên android đang thế nào gom vào 1 lần")
Đối chiếu tới `a2bb5bb` (31/12 14:47; 16:00 xem lại vẫn chưa có commit mới hơn). Commit bên này `4edd94d`, có trong Bản 25.
- **Ngắt câu (15cq mục 4), đã viết:** `Speech/LineCut.swift` chép `LineCut.java`, thay `SpeechText.split` (cắt cứng ở 30 chữ nên hay đứt giữa từ). Chữ không cách từ thì cắt ở hết cụm, tối đa 31 chữ một dòng, nói chậm thì dòng ngắn hơn. Giờ từng dòng tính theo chỗ có tiếng nói: `SpeechEngine.heard` giữ tiếng câu vừa lọc, `Hearer.voice` đưa sang `LineCut.times`.
- **Mép thẻ (15cq mục 3), đã viết:** `Look/PopCard.swift`, nội dung cao hơn thẻ thì đáy mờ dần, để biết là cuộn được.
- **Không cần chép:** "Sát đáy" (iPhone vốn đúng, cách 14pt).
- **Sơn chọn 16:22:** gom màn Mô hình nghe (15co) và đổi tên mục (15cq mục 2), xem mục 68. **Chưa chọn:** Whisper turbo qua Groq (15cr), bên Android Sơn cũng chưa chọn.
**Kiểm (macos-15, lượt 52931537961):** bài "cắt dòng tiếng Nhật" (đủ chữ, không dòng nào quá 31 chữ, bỏ khoảng lặng 8 giây), nghe tiếng Nhật và Việt bằng mọi bộ nghe, phụ đề AI trong trình phát, "PikPak dịch", tải đủ 11 mô hình, mười hai bảng; đã xem ảnh ba thẻ có mép mờ.
**Lưu ý:** phim đã nghe trước thì giữ dòng cũ; muốn thấy cách ngắt mới thì Thêm → Phim đang nói → chọn lại tiếng. **CHƯA thử** trên phim thật.

## 68. Bản 25: màn Mô hình nghe mỗi mô hình một dòng, tên mục rõ hơn (Sơn 31/12 16:22: "Làm thêm 4-5 và build luôn đi")
**`Speech/SpeechViews.swift` viết lại:** `SpeechRow` (7 dòng, cả họ TinyASR là một dòng), `SpeechScreen` chia nhóm "Đã tải", "Chưa tải", `SpeechModelScreen` là trang riêng có dung lượng, bản, Tải, Cập nhật, Xoá khỏi máy; TinyASR mỗi gói tiếng một thẻ. Trang mở bằng `navigationDestination(item:)`, **đừng đổi sang NavigationLink trong dòng**: tải xong dòng nhảy nhóm thì trang đang mở sẽ tự đóng.
**Tên trong thẻ Phụ đề:** "PikPak dịch sang tiếng Việt", "iPhone dịch sang tiếng Việt", "Máy dịch sang tiếng Việt" (trước là "... nghe và dịch", "Máy nghe rồi dịch"). "iPhone nghe, Gemini dịch" giữ nguyên. File phụ đề lưu ra cũng theo tên mới (`pikpak-dich-sang-tieng-viet`).
**Bài thử mới:** `bam-mo-hinh` (`SettingsTests.testModels`: đi từ Cài đặt, tải một gói TinyASR, trang không tự đóng, xoá có hỏi lại) và ảnh `mh-*`; `-mo-hinh haas --screen speech` mở thẳng trang một mô hình. Bài "phụ đề AI" cần gọi kèm "tải mô hình nghe", không thì báo "không mở được bộ dò tiếng nói".
**Kiểm (macos-15-intel, lượt 52942020423):** bấm thử đạt, cập nhật mô hình đạt, cắt dòng đạt, dịch cho iPhone thật đạt, mười hai bảng mở được, đã xem ảnh cả hai nền, có cả lúc báo Zipformer có bản BKAI. Hai bài "phụ đề AI" chạy lại trên đúng mã Bản 25: lượt 52952704150 (macos-15).
**Nhờ Sơn thử theo thứ tự:** (1) Cài đặt → Phụ đề → Mô hình nghe: có báo BKAI, bấm Cập nhật, xong dòng thành "Zipformer tiếng Việt BKAI"; (2) vào trang một mô hình rồi quay ra; (3) thẻ Phụ đề màn ngang: mép dưới mờ, tên mục mới; (4) phim Nhật nghe bằng Haas-ja: dòng có còn đứt giữa từ, chữ có khớp lúc nói. Phim đã nghe trước giữ dòng cũ, phải chọn lại tiếng ở Thêm → Phim đang nói hoặc thử phim khác.

## 69. Rà toàn bộ mã (Sơn 31/12/2026: "Rà toàn bộ code, liệt kê lỗi theo số, chưa sửa")
**Đã sửa hết trên `dev`, xem mục 70 (1–15), 71 (16–25), 72 (26–56).**
Rà trên mã Bản 25 (`dev`). **Chỉ đọc mã, chưa chạy lại lỗi nào.** Không đọc: `Readability.js` (của Mozilla), `SelfTest.swift`, `UITests/`. Số dòng tính ở mã Bản 25.
**Nặng**
1. `SubtitleModel.ready:452`, `startTranslating:582`, `PlayerModel.checkReady:541`: bộ dịch lỗi hoặc mất mạng thì phim đứng mãi ở "Đang chuẩn bị phụ đề"; chỉ PikPak dịch có hạn chờ 6 giây. Bấm "Xem luôn" được, nhưng tua là kẹt lại. (Android 1)
**Vừa**
2. `PlayerModel.pause:612`: đang chờ phụ đề thì lệnh dừng bị bỏ qua (cuộc gọi, rút tai nghe, ra khỏi app), đủ chữ là phim tự chạy.
3. `DownloadManager.runRenewing:211`: chỉ tự xử lý link hết hạn; mất mạng hoặc máy chủ trả 503 thì việc tải thành hỏng, không tự tải tiếp.
4. `HeardFilm.stumbled:438`: bốn lần hỏng là ngừng nghe, có mạng lại không tự nghe tiếp.
5. `SubtitleModel:576`: hết lượt hoặc khoá hỏng là ngừng dịch; nhập khoá mới không tự dịch tiếp.
6. `GeminiClient:312`: mất mạng mà thử lại vẫn trừ lượt trong ngày.
7. `SubtitleFile.swift:146`, `SubtitleFolder.fits:79`: file chỉ khớp SxxExx hoặc "Tập 1" đã tự bật cho phim khác.
8. `SubtitleModel.saveNow`, `SubtitleFolder.keep:112`: lưu phụ đề luôn ghi đè; hai phim cùng tên hoặc hai file nguồn khác nhau đè nhau. (Android 4)
9. `WebSubtitle.swift:106`: mẩu HLS đầu tải hỏng thì phụ đề cả phim lệch giờ. (Android 17)
10. `LineCut.words:34`: cắt dòng trong số "1,500,000", "3.5" và ở mọi dấu phẩy khi đã đủ 16 chữ. (Android 7)
11. `PlayerModel.swift:376, 461`: qua cửa sổ nhỏ hoặc đổi link dự phòng thì mất rãnh tiếng, phụ đề trong phim đã chọn.
12. `BrowserTab.received:574`: trang đổi phim không tải lại thì danh sách bắt được giữ cả phim cũ; đủ 20 mục là không bắt thêm.
13. `AdBlocker.update:251`: một danh sách tải hỏng là bỏ cả lượt, bộ lọc cũ mãi và mở app lần nào cũng tải lại hết.
14. `WebAddress.url:95`: gõ địa chỉ số (router, NAS) thành tìm kiếm; tên `.local` bị ép https.
15. `MovieInfo.get:181`: mọi mã 4xx, kể cả 403 và 429, coi là không có phim; lấy cả thư mục mà bị chặn thì cả loạt bị ghi "không tìm thấy" một ngày.
**Nhẹ: phụ đề**
16. `SubtitleFile.swift:99`: `.ass` có hình vẽ `\p1` hiện dãy số lên hình. (Android 9)
17. `SubtitleFile.swift:67`: SRT thiếu dòng trống thì số thứ tự dính vào lời câu trước. (Android 16)
18. `SubtitleFile.swift:112`: không đổi `&quot;`, `&#39;`. (Android 15)
19. `SubtitleFile.swift:30`: UTF-16 không dấu đầu đọc nhầm; UTF-8 hỏng vài byte thì đoán sai bảng mã cả file. (Android 8)
20. `SubtitleFolder.safe:95`: tên quá 200 byte mất đuôi `.goc`, `.vi`, bản dịch đè bản gốc.
21. `SubtitleModel.saveNow:641`: câu bộ dịch từ chối không tính, file mang tên "dang-do" mãi và không tự mở.
22. `WebSubtitle.swift:55, 80`: cookie của máy chủ danh sách gửi cho cả máy chủ khác chứa mẩu.
23. `WebSubtitle.swift`: mẩu BYTERANGE tải cả file nhiều lần.
24. `NameList.swift:131`: vượt được mức 200 tên.
25. `HeardFilm.save:602`: đĩa đầy thì không báo. (Android 14)
**Nhẹ: xem phim, tải, NAS, thư viện**
26. `FloatingWindow.swift`: hết phim trong cửa sổ nhỏ không sang tập kế.
27. `PlayerModel.swift:722`: thư mục có nhiều bản của một phim thì "Tập kế" là bản khác của chính nó.
28. `AddLinksSheet.swift:40`: một lần lỗi là danh sách "PikPak tải gần đây" ngừng cập nhật.
29. `AddLinksSheet.swift:129`: gửi dở nhiều link mà link này là phần đầu link kia thì link còn lại hỏng.
30. `FileDownload.swift:91`: có lưu ETag mà không so khi tải tiếp; tải một mạch và HLS không kiểm chỗ trống trước.
31. "Danh sách của tôi" không bỏ phim đã xoá khỏi máy.
32. `NasConnection.link:52`: nhớ đường đi 2 phút, vừa rời Wi-Fi nhà mở phim có thể dùng địa chỉ cũ.
33. `FTPClient.humanLine:146`: tên người dùng, nhóm có dấu cách thì mục bị ẩn.
34. `NasForm.hostOnly:275`: dán địa chỉ kèm cổng thì cổng dính vào tên máy, nối hỏng.
35. `LocalFiles.setAside:55`: dời hỏng để lại thư mục rỗng.
36. `PickDeck.swift:64`: kho lớn đã xem gần hết thì báo hết phim chưa xem dù còn.
37. `SearchScreen.swift:211`: tìm ra ảnh, phụ đề, pdf nhưng bấm không mở.
**Nhẹ: trình duyệt, Telegram, công cụ**
38. `BrowserTab.swift:993`: trang hết bộ nhớ thì tự tải lại không giới hạn.
39. `clearHistory`: không xoá thẻ vừa đóng, cỡ chữ theo trang, trang được mở cửa sổ.
40. `HLSPlaylist.stillGrowing:77`: hỏi lại hỏng thì kênh trực tiếp bị coi là phim ngắn.
41. `AdBlocker.compile:306`: một quy tắc tự viết sai làm hỏng cả nhóm; ngoại lệ tự viết không gỡ được luật tải về.
42. `FilterConverter.hide:85`: bỏ qua vài loại ngoại lệ, có thể ẩn nhầm.
43. `ReaderMode:87`: chế độ đọc trong thẻ riêng tư dùng kho cookie thường.
44. `TelegramTalk.markRead`: ra app rồi quay lại màn chat thì tin mới không được đánh dấu đã đọc.
45. `TelegramModel.useProxy:662`: proxy mới hỏng thì mất luôn proxy cũ.
46. `TelegramChatView.swift:507`: gửi file, ảnh hỏng thì chữ đang gõ và tin đang trả lời mất.
47. `sendPicked`: một ảnh hỏng thì các ảnh sau không gửi.
48. `StorageScreen.clean:139`: dọn "File tạm" lúc phim web đang thu nhỏ xoá cả phần đang dùng.
49. `SpeedScreen.biggest:174`: luôn đo bằng phim xem gần nhất; phim đó đã xoá thì đo lần nào cũng lỗi.
**Còn nghi, phải thử mới chắc**
50. `GeminiClient:346`: một mô hình bị từ chối (403) thì cả khoá bị coi là hỏng.
51. `PikPakAPI.swift:207`: đăng nhập lại gặp lỗi tạm thời cũng bị đăng xuất.
52. `DownloadManager.safe:339`: tên tiếng Nhật dài có thể quá 255 byte, tải xong không đặt được tên.
53. Xem phim Telegram: chỉ dọn file tạm lúc mở lại app, không kiểm chỗ trống.
54. `QBittorrent.add:70`: bản mới có thể trả 409 khi magnet đã có, app báo "lỗi 409".
55. Phụ đề Shift-JIS, EUC-JP: giao cho iOS đoán bảng mã. (Android 8)
56. `NasConnection.retrying`: sai mật khẩu cũng thử hai lần, có thể làm NAS khoá tài khoản sớm.

**So 22 lỗi phụ đề Android (mục 15cv của họ):** iPhone có 1, 4, 7, 8, 9, 14, 15, 16, 17. Không bị 2, 3, 5, 6, 10, 11, 12, 13, 18, 19, 20, 21. Lỗi 22 không áp dụng.

## 70. Sửa lỗi 1–15 của mục 69 (Sơn 31/12/2026: "Sửa lỗi 1 đến 15")
**Có trong Bản 26.** Số dưới đây là số ở mục 69.
1. Bộ dịch im hoặc báo lỗi quá 30 giây (`SubtitleModel.isStuck`), hay phải chờ từ 20 giây, hay không có gói dịch của iPhone: phim cứ chạy, bản dịch về sau vẫn hiện. Dịch lại được thì lần tua sau lại chờ như cũ.
2. Lệnh dừng lúc đang chờ phụ đề (cuộc gọi, rút tai nghe, ra khỏi app, màn hình khoá): thôi chờ và đứng yên. Mở màn tìm phụ đề, thư mục, tên riêng thì dùng `PlayerModel.rest()`, `endRest()`: đóng màn đó thì phát hoặc chờ tiếp.
3. Mất mạng, 408, 429, 5xx: việc tải tự thử lại, nghỉ 5 giây tăng dần tới một phút, 30 lần không thêm được byte nào mới báo hỏng (khoảng 25 phút); chưa tải được gì thì 4 lần. Có ghi chú dưới tên phim. NAS cũng vậy.
4. Bộ nghe hỏng bốn lần thì phim thôi chờ chữ nhưng vẫn thử lại, 20 giây tăng dần tới hai phút, hỏng 15 lần liền mới thôi hẳn. Lỗi của chính bộ nghe thì vẫn dừng ngay như trước.
5. Hết lượt hoặc khoá hỏng: đổi khoá, đổi bộ dịch, đổi mô hình Groq thì dịch tiếp ngay (`Translators.edition`); không thì mười phút hỏi lại một lần. Trong lúc đó phim không chờ bản dịch.
6. Mất mạng, máy chủ hỏng, mô hình không còn: không trừ lượt Gemini. Groq: mất mạng không trừ.
7. Khớp SxxExx phải cùng tên phim. Tên chỉ có số tập chỉ nhận khi phụ đề nằm cùng thư mục với phim. Phụ đề tải kèm phim web ghi dấu "web:" nên vẫn nhận cho file trong máy. **File cũ trong Phu de tên kiểu "Tập 1.vi" lưu từ trước không tự nhận nữa, phải chọn tay một lần.**
8. Lưu phụ đề AI ghi dấu "ai:phim|nguồn": chỉ ghi đè bản của đúng phim, đúng nguồn, trùng tên với file khác thì thêm " (2)". Lưu bản đủ thì bỏ bản `.dang-do.` của chính phim đó.
9. Phụ đề HLS thiếu mẩu đầu: suy ra gốc giờ từ `#EXTINF` (`WebSubtitles.starts`), nhận cả hai kiểu ghi giờ.
10. Cắt dòng chỉ ở dấu cách đứng sau dấu câu, như bản Android; không cắt trong số, cả tiếng Nhật.
11. Mở lại từ cửa sổ nhỏ hoặc sang link dự phòng: giữ rãnh tiếng, phụ đề, kể cả đang tắt phụ đề. Phim không có phụ đề bên trong cũng giữ rãnh tiếng.
12. Trang đổi địa chỉ không tải lại: có video mới thì bỏ video và phụ đề của phim trước; chưa có gì mới thì giữ. Đủ 20 thì bỏ dòng kém nhất (bị từ chối, file lẻ cũ nhất, dòng cũ nhất). `CaptureScript` và `research/capture/capture.js` sửa cùng nhau.
13. Mỗi danh sách lọc cất chữ của lần tải gần nhất, hỏng thì dùng bản cất. Danh sách hỏng mà chưa có bản cất: lần đầu giữ bộ lọc cũ, lần sau bỏ qua danh sách đó để các danh sách khác vẫn cập nhật.
14. Gõ địa chỉ IPv4, `localhost`, `.local`, `.lan`, có cổng hay đường dẫn đều mở bằng http.
15. Chỉ 404 và 410 là không có phim. 403, 429 báo lỗi, không ghi "không tìm thấy". Riêng trang đầu (r18.dev) trả 403 mà trang sau trả lời rõ là không có thì vẫn tính là không có phim (sửa thêm trước khi dựng, bài "phim không tìm thấy" bắt được). Lấy cả thư mục: lỗi thì nghỉ dài dần, sáu phim liền thì dừng và nói rõ.

**Đã thử trên giả lập** (lượt 52991561224, 52994193427, 52995651198), bài nào hỏng đã sửa và chạy lại đạt; mã dịch được cho iPhone thật. Tám bài mới tên bắt đầu bằng "vá lỗi:", thêm phần dừng lúc chờ chữ trong bài "phụ đề AI trong trình phát" (bài này cần chạy kèm "tải mô hình nghe"). Thử lộ thêm hai chỗ đã sửa: câu Nhật vẫn cắt giữa số ở `LineCut.score`; tin báo video có khi tới trước tin đổi địa chỉ trang (`caughtAt`).
Chưa chạy lại toàn bộ bài thử; làm trước khi dựng.

**Chỉ thử được phần tính toán hoặc chưa thử, cần máy thật:** 1 và 5 (bộ dịch hỏng rồi có lại, với khoá thật), 4 (mất mạng lúc đang nghe), 11 (cửa sổ nhỏ thật, rãnh tiếng; giả lập chỉ thử mở lại và rãnh phụ đề), 13 (danh sách lọc hỏng khi cập nhật), 15 (bị chặn lúc lấy cả thư mục), 3 với NAS.

**Sơn cần thử sau khi dựng, theo thứ tự:**
1. Mở phim có phụ đề AI kèm dịch, đang chờ chữ thì khoá máy hoặc ra khỏi app: phim không tự chạy tiếng. Quay lại bấm phát được.
2. Tắt mạng giữa lúc xem có dịch: phim không đứng quá khoảng nửa phút. Bật mạng lại: chữ và bản dịch tự có tiếp.
3. Đang tải phim thì tắt Wi-Fi một phút rồi bật: việc tải tự chạy tiếp.
4. Phim nhiều rãnh tiếng: chọn rãnh khác, thu nhỏ rồi phóng to, rãnh và phụ đề giữ nguyên.
5. Trong trình duyệt: gõ địa chỉ số của router hay NAS; trang đổi phim không tải lại thì danh sách chỉ còn phim mới.
6. Mở phim tên chỉ có số tập: không tự bật phụ đề của phim khác.
7. Lưu phụ đề AI của hai phim cùng tên: ra hai file.
8. Cài đặt, cập nhật bộ lọc quảng cáo; lấy thông tin phim cả thư mục.

## 71. Sửa lỗi 16–25 của mục 69 (Sơn 31/12/2026: "Sửa lỗi 16 đến 25")
**Có trong Bản 26.** Số dưới đây là số ở mục 69.

16. `.ass`: bỏ phần giữa `{\p1}` và `{\p0}` (hình vẽ), như bản Android.
17. SRT thiếu dòng trống: dòng số ngay trên giờ của câu sau không còn dính vào lời câu trước. Chỉ bỏ khi file có đánh số.
18. Đổi mọi ký hiệu HTML dạng số, `&quot;`, `&apos;`; `&amp;` đổi sau cùng.
19. Đọc UTF-16 không dấu đầu; UTF-8 hỏng vài byte vẫn đọc là UTF-8; nhận Shift-JIS, EUC-JP theo chữ hiragana, Windows-1258 theo chữ đ và ư. Còn lại vẫn để iOS đoán.
20. Tên file quá dài thì cắt ở giữa, giữ 60 byte cuối, nên `.goc`, `.vi` còn nguyên.
21. Câu bộ dịch từ chối tính là xong: file không còn mang tên `dang-do`, câu đó ghi lời gốc như đang hiện trên hình.
22. Cookie lấy riêng theo từng máy chủ (danh sách và từng mẩu), bỏ cookie đi kèm phim; `Authorization` không gửi sang máy khác.
23. Mẩu `BYTERANGE`: mỗi file tải một lần rồi tự cắt. Một file quá 8 MB thì vẫn từ chối như trước.
24. Bảng tên riêng: chặn ở 200 cả khi gõ xong bấm Xong hay Enter, báo rõ, giữ chữ đang gõ. Sửa tên có sẵn vẫn được khi bảng đầy.
25. Không cất được phụ đề AI (đĩa đầy): báo một lần bằng thẻ, ghi ở dòng trạng thái trong bảng Phụ đề, cứ 20 giây cất lại khi còn nghe.

**Đã thử trên giả lập** (lượt 52999523564: 14 đạt, 2 hỏng; sửa rồi chạy lại hai bài đó cùng các bài liên quan ở lượt 53000912699: đạt hết, dịch được cho iPhone thật). Ba bài mới: "vá lỗi: đọc file phụ đề khó", "vá lỗi: phụ đề HLS cắt khúc…", "vá lỗi: lưu phụ đề có câu bộ dịch không chịu". Hai chỗ hỏng, đã sửa:
- Tên file: iPhone tách rời dấu khi ghi tên, chữ Việt dài thêm gần nửa; `SubtitleFolder.safe` giờ tính theo độ dài đó.
- Lỗi 12 (mục 70) còn sót khi máy chậm, lúc đạt lúc hỏng: video cũ vẫn nằm lại. Nguyên nhân suy ra từ mã, chưa bắt được tận nơi: tin báo muộn làm video cũ trông như mới. `BrowserTab.noticed` giờ nhớ cả địa chỉ trang, `capture.js` bỏ tin 'perf' muộn của phim cũ. Mới đạt một lượt sau khi sửa, để ý bài "trang đổi phim" khi chạy toàn bộ.

Chưa chạy lại toàn bộ bài thử; làm trước khi dựng. **Chưa thử thật:** đĩa đầy (25, chỉ thử bằng cách chặn chỗ ghi), câu bị bộ dịch thật từ chối (21), màn Bảng tên riêng lúc đầy (24, chỉ thử phần tính toán), cookie với trang thật (22).

**Sơn cần thử thêm sau khi dựng, tiếp danh sách ở mục 70:**
9. Mở vài file phụ đề cũ từng bị lỗi chữ hoặc hiện dãy số trên hình.
10. Dịch xong cả phim rồi lưu: tên file không có `dang-do`, mở lại phim thì phụ đề tự bật.
11. Phụ đề của trang web vẫn tải được như trước.

## 72. Sửa lỗi 26–56 của mục 69 (Sơn 31/12/2026: "Sửa tiếp từ lỗi 26")
**Có trong Bản 26.** Số dưới đây là số ở mục 69.

26. Hết phim trong cửa sổ nhỏ: đánh dấu đã xem, sang tập kế ngay trong cửa sổ (theo công tắc tự sang tập). Tập kế không mở được ở đó thì đóng cửa sổ, vào app thấy thẻ tập kế chờ bấm. Hết tập thì đóng phim.
27. "Tập kế" bỏ qua bản khác cùng mã phim (`PlayerModel.isCopy`). Tên có số tập, cd1/cd2, -A/-B vẫn tính là phần sau.
28. Danh sách "PikPak tải gần đây" gặp lỗi thì 30 giây hỏi lại; chỉ dừng khi hết phiên hoặc đòi xác minh.
29. Bỏ link đã gửi thì so cả link (`PastedLinks.without`).
30. ETag khác lần trước: tải lại 64 KB ở một khúc đã có rồi so, khác thì bỏ phần cũ, giống thì tải tiếp (PikPak đổi link hay đổi dấu). Tải một mạch và HLS kiểm chỗ trống; HLS ước dung lượng theo các mẩu đã về.
31. Xoá phim khỏi máy thì bỏ khỏi "Danh sách của tôi", hoàn tác thì trả lại. Mở danh sách cũng dọn phim không còn file.
32. Mở phim NAS: đường đã nhớ thì gõ cửa trước, không trả lời thì dò lại.
33. FTP kiểu cũ: tìm dung lượng đứng ngay trước ngày, tên người dùng và nhóm có dấu cách vẫn đọc được.
34. Dán địa chỉ NAS kèm cổng, tên đăng nhập: tách ra, cổng dùng khi ô Cổng trống.
35. Dời file hỏng thì xoá luôn thư mục tạm vừa tạo.
36. Bốc phim: bốc 60 lần không trúng thì lọc cả kho.
37. Tìm kiếm: bấm ảnh, chữ, pdf mở như trong thư mục.
38. Trang bị iOS tắt ba lần trong hai phút thì thôi tải lại, báo trang nặng quá.
39. Xoá lịch sử xoá cả thẻ vừa đóng, cỡ chữ theo trang, trang được mở cửa sổ.
40. Hỏi lại danh sách HLS hỏng thì thử thêm một lần; vẫn hỏng thì coi là trực tiếp nếu danh sách đã bỏ các mẩu đầu.
41. Quy tắc tự viết sai thì bỏ đúng quy tắc đó và báo số lượng. Ngoại lệ tự viết được ghép vào các danh sách tải về, đổi ngoại lệ thì dựng lại từ chữ đã cất.
42. Hiểu thêm `#@#` không ghi trang, ngoại lệ cho luật ẩn riêng từng trang, `$elemhide`, `$generichide`, `$specifichide`. `adblock.format` lên 4 nên lần mở đầu bộ lọc tự dựng lại.
43. Chế độ đọc của thẻ riêng tư dùng kho riêng tư.
44. Quay lại app thì tin mới trong màn chat đang mở được đánh dấu đã đọc.
45. Proxy Telegram mới: đang có proxy thì thử cái mới trước, không vào được thì giữ cái cũ.
46, 47. Gửi file, ảnh hỏng thì trả lại chữ và tin đang trả lời; gửi nhiều mục thì mục hỏng bỏ qua, cuối cùng báo một lần.
48. Dọn "File tạm" chừa phần phim web đang mở và file trang web đang tải.
49. Đo tốc độ: phim xem gần nhất không còn thì tìm phim khác.
50. 403 của riêng một mô hình Gemini: nghỉ mô hình đó một giờ, sang mô hình khác; mô hình nào cũng 403 mới báo khoá hỏng.
51. Đăng nhập lại PikPak gặp lỗi tạm thời (5xx, quá nhiều lượt): giữ phiên, nghỉ một phút, không đăng xuất.
52. Tên file tải về tính theo byte trên đĩa, tối đa 200.
53. Phim Telegram: gần hết chỗ thì dọn phim đã xem trước khi mở, vẫn dưới 500 MB thì báo; đang xem mà còn dưới 200 MB thì dừng tải. Đóng phim cũng dọn, giữ khoảng 2 GB.
54. qBittorrent trả 409: báo "có thể đã có sẵn".
55. Đã sửa cùng lỗi 19 (mục 71).
56. Sai mật khẩu NAS thì không thử lại, cả lúc tải.

**Đã thử trên giả lập** (lượt 53012955116; lượt 53013020886 dịch được cho iPhone thật): mọi bài "vá lỗi:" đạt, trong đó năm bài mới (tập kế, link dán, địa chỉ NAS, FTP, lỗi PikPak; file trên máy chủ đã thay; danh sách bỏ phim đã xoá; Gemini cấm một mô hình, qBittorrent 409; ngoại lệ của luật ẩn). Các bài chặn quảng cáo đạt, 94199 quy tắc, WebKit không từ chối cái nào. Bài "trang đổi phim" đạt thêm một lượt nữa.
Bài "đi thẳng: khung con bị chặn" hỏng ở lượt đó vì gọi không có chữ "thẳng" nên máy thử không dựng mạng giả; chạy lại đúng cách (lượt 53014753592) thì cả nhóm "đi thẳng" đạt.
Quy tắc tự viết sai (41) chưa có bài thử nào có quy tắc sai thật.
**Chạy toàn bộ trước khi dựng** (lượt 53053697403, macos-15): 161 dòng đạt. Chỗ hỏng: nhóm "đi thẳng" (cần mạng giả, chạy riêng thì đạt), mô hình nghe (gói đã được bài trước tải, chạy riêng lượt 53058199710 đạt), DNS mullvad (máy chủ không trả lời máy thử, Bản 25 cũng hỏng y vậy), "phim không tìm thấy" (lỗi thật do sửa lỗi 15, đã sửa, lượt 53061203827 đạt). Mười hai bảng trong trình phát mở được, nhóm giao diện đạt (53058212304), mã cuối dịch được cho iPhone thật (53061217180).

**Chưa thử, cần máy thật:** 26 (cửa sổ nhỏ), 32, 34 và 56 với NAS thật, 28 và 51 với PikPak, 38, 43, 44, 46, 47, 48, 53. Phần 45: tên lệnh đã gọi thử trên thư viện TDLib cùng bản, chưa thử với proxy thật.

**Sơn cần thử thêm sau khi dựng, tiếp danh sách ở mục 70, 71:**
12. Phim bộ: thu vào cửa sổ nhỏ, để hết tập, tập sau tự chạy. Phim có nhiều bản: nút tập kế không ra bản khác của chính nó.
13. Đang xem phim NAS ở nhà, tắt Wi-Fi rồi mở phim khác qua Tailscale: phim mở được.
14. Tìm kiếm trong Thư viện, bấm một ảnh hoặc file chữ: mở ra.
15. Xoá một phim trong máy đang nằm trong "Danh sách của tôi": mất khỏi danh sách, bấm Hoàn tác thì có lại.
16. Trình duyệt: vài trang hay vào vẫn sạch quảng cáo, không mất phần nào của trang (bộ lọc dựng lại).
17. Telegram: gửi vài ảnh một lần, ra app rồi vào lại màn chat, xem hết một phim rồi mở phim khác.
18. Cài đặt, đo tốc độ và dọn file tạm.
