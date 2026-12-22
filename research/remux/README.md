Thử `Sources/Remux/ts2mp4.c` trên Linux (cần gcc, ffmpeg), chạy ở thư mục gốc của repo:

    gcc -D_FILE_OFFSET_BITS=64 -O1 -g -fsanitize=address,undefined -ISources/Remux Sources/Remux/ts2mp4.c research/remux/main.c -o /tmp/t
    /tmp/t phim.ts - phim.mp4          # hoặc: hinh.ts tieng.ts phim.mp4

So khung hình: `ffmpeg -i phim.ts -map 0:v -fps_mode passthrough -f md5 -` với file .mp4 phải ra cùng mã.
`fuzz.py` phá ngẫu nhiên các file mẫu a0.ts, hevc.ts, mp3.ts, ads.ts (tự tạo bằng ffmpeg) và chạy `./t` cùng thư mục.
