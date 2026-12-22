#ifndef TS2MP4_H
#define TS2MP4_H

enum {
    TS2MP4_OK = 0,
    TS2MP4_UNSUPPORTED = 1, // kiểu hình hoặc tiếng chưa hỗ trợ: giữ nguyên file .ts
    TS2MP4_IO = 2,          // đọc, ghi hỏng hoặc hết chỗ
    TS2MP4_CANCELLED = 3,
    TS2MP4_MEMORY = 4
};

/// Chuyển phim MPEG-TS sang vỏ MP4, không nén lại nên không giảm chất lượng.
/// `audio` là file tiếng riêng (cũng là TS), có thể NULL. `step` nhận phần đã làm (0...1), trả về khác 0 để dừng.
int ts2mp4(const char *video, const char *audio, const char *out, int (*step)(void *, double), void *context);

#endif
