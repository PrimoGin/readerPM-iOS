# CLAUDE.md — readerPM-iOS

App readerPM cho iPhone. Bản Android nằm ở repo PrimoGin/readerPM và làm trong phiên riêng.

## Cách làm việc với anh Sơn
- Trả lời bằng tiếng Việt. Anh xưng "anh", gọi Claude là "em".
- Đầu mỗi phiên: đọc `HANDOFF.md` mục 0, tóm tắt trạng thái, liệt kê việc còn mở theo số, rồi hỏi anh chọn việc nào trước. Chưa sửa gì khi anh chưa chọn.
- Bàn với anh trước, đề xuất việc dưới dạng danh sách đánh số. Lỗi anh báo thì sửa luôn được, nhưng chưa dựng.
- Thay đổi giao diện: làm mô phỏng cho anh duyệt trước. Dùng Lucian UX/UI (skill lucian-uxui) làm tham khảo chính.
- **Chỉ build khi anh nói "build".** Gom hết việc vào một lần; trước khi build rà mã tìm lỗi khác và chạy bài thử trên giả lập.
- Sau khi build: mở gói ra kiểm, rồi ghi rõ anh cần thử gì, theo thứ tự. Nói rõ cái gì đã thử, cái gì chưa.
- Sau mỗi phần việc: cập nhật `HANDOFF.md`, kể cả mục 0.
- Repo này CÔNG KHAI: HANDOFF, commit, nhật ký, ảnh thử ai cũng xem được. Không ghi chuyện riêng của anh, tên phim, tên trang, mã phim. Không ghi khoá API, mật khẩu, token; không nhờ anh gửi khoá trong chat (anh tự nhập trong app, lưu Keychain).

## Nhánh
- `dev`: viết mã và `HANDOFF.md`, đẩy lên không dựng gì. Mặc định chỉ sửa ở đây.
- `main`: chỉ đụng khi anh nói "build". Đẩy lên là máy Mac của GitHub dựng và phát hành bản đánh số mới, Releases giữ 3 bản mới nhất.
- Phiên tự tạo nhánh `claude/...` thì đưa mã về `dev`.
- Cách đưa mã từ `dev` sang `main`: đầu mục 0 của `HANDOFF.md`.

## Mã nguồn
- SwiftUI, iOS 17 trở lên, XcodeGen (`project.yml`), dựng bằng Xcode 26. Gói .ipa không ký, anh tự ký lúc cài. Máy anh: iPhone 15 Pro, iOS 27.
- Trên Linux không dịch được Swift: soi cú pháp bằng `python3 tools/check.py`, dịch và chạy thử bằng `tools/thu.sh`. Xem `tools/README.md`.
- Bài thử: `Sources/SelfTest.swift` (chỉ có ở bản Debug) và `UITests/`. Viết tính năng mới thì thêm bài thử.
- Mã Android để tham khảo: repo PrimoGin/readerPM, nhánh `dev`. Chỉ đọc, không sửa. Kho mô hình `asr-models` do phiên Android đưa file lên.

## Ranh giới
- Không tích hợp nguồn tìm phim hay torrent (Torrentio, kho Stremio). Không phá DRM, không lách giới hạn máy chủ PikPak.
- Không tự giải ô xác minh "không phải robot": người dùng tự bấm.
- Bắt link viết chung cho mọi trang, không viết riêng cho trang nào.
- App không bao giờ tự xoá phim có sẵn trong kho PikPak của anh.
- App để anh dùng cá nhân, không chia sẻ cho ai.
