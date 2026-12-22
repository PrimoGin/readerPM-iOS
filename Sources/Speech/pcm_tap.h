#ifndef PCM_TAP_H
#define PCM_TAP_H
#include <stddef.h>
#include <stdint.h>

/// Hứng tiếng từ một VLC chạy ngầm (khối "smem"): VLC đẩy vào, luồng nghe lấy ra. Đầy thì VLC tự chờ.
typedef struct PCMTap PCMTap;

PCMTap *pcm_tap_new(int seconds);
/// Tuỳ chọn `:sout=...` cho VLC: tiếng 16 kHz một kênh, nhanh hết mức máy đọc được.
void pcm_tap_option(PCMTap *tap, char *out, size_t size);
/// Lấy tối đa `max` mẫu; chờ tối đa `wait_ms`. `at` là mili giây kể từ mẫu đầu tiên VLC đưa ra.
int pcm_tap_read(PCMTap *tap, int16_t *out, int max, int wait_ms, int64_t *at);
/// Thôi nhận: mọi chỗ đang chờ được thả ra. Gọi trước khi dừng VLC.
void pcm_tap_close(PCMTap *tap);
/// Chỉ gọi khi VLC đã dừng hẳn.
void pcm_tap_free(PCMTap *tap);

#endif
