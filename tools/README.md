# Công cụ kiểm thử
Chạy ở gốc repo, cần `gh` (biến `GH_TOKEN`), `python3`. Không có trình biên dịch Swift trên Linux nên phải nhờ máy Mac của GitHub.
Kết quả để ở `/tmp/rpm` (đổi bằng biến `RPM_OUT`): `log`, ảnh `*.jpg`.

| Lệnh | Để làm gì |
|---|---|
| `python3 tools/check.py` | soi cú pháp mọi file Swift; in "Đạt" hoặc chỗ sai. Cần `pip install tree-sitter tree-sitter-swift` |
| `tools/thu.sh "bài\|bài" [giây]` | gọi bài thử trên giả lập ở cả hai loại máy (nhánh đang đứng, phải đẩy lên trước), chờ máy nào xong trước. Gọi `tools/thu.sh "" [giây]` để chờ tiếp |
| `tools/xem.sh [lượt]` | in ĐẠT, HỎNG, lỗi dịch, và tách ảnh ra. Không ghi lượt thì lấy lượt vừa xong |
| `python3 tools/ghep.py ra.png tên tên` | ghép vài ảnh thành một tấm để xem |
| `tools/dung.sh [giây]` | chờ lượt dựng mới nhất (`tools/dung.sh 0` để xem ngay) |
| `tools/kiem-ipa.sh 25 "chuỗi mới"` | tải bản vừa phát hành, kiểm số bản, thư viện, chuỗi mới |

Mỗi lệnh chờ tối đa 540 giây rồi trả về, chưa xong thì gọi lại.
