#ifndef MP4_SOUND_H
#define MP4_SOUND_H
#include <stddef.h>
#include <stdint.h>

/// Rãnh tiếng của một file MP4, coi như một dòng tiếng liền mạch (AAC có đầu ADTS, AC-3, MP3) bắt đầu từ giây tuỳ ý.
/// Dùng cho phim trên mạng: bắt VLC nhảy tới giữa MP4 qua HTTP thì phần lớn các lần nó mất luôn tiếng.
typedef struct MP4Sound MP4Sound;

/// `moov`: ruột khối moov. `track`: số rãnh, hoặc -1 là rãnh tiếng đầu tiên. NULL khi không có tiếng dùng được.
MP4Sound *mp4_sound_new(const uint8_t *moov, size_t size, int track, double from_seconds);
void mp4_sound_free(MP4Sound *s);
/// Giây trong phim của mẫu tiếng đầu tiên, và tổng số byte của dòng tiếng.
double mp4_sound_start(const MP4Sound *s);
int64_t mp4_sound_size(const MP4Sound *s);
/// "aac", "ac3" hoặc "mp3".
const char *mp4_sound_type(const MP4Sound *s);

/// Muốn đọc dòng tiếng từ `at`: cần khúc nào của file (`from`...`to`, tính cả hai đầu). 0 là hết.
int mp4_sound_need(const MP4Sound *s, int64_t at, int64_t most, int64_t *from, int64_t *to);
/// Có khúc đó rồi: xếp thành dòng tiếng. Trả về số byte ghi vào `out` (không quá `most`), -1 khi khúc thiếu.
int64_t mp4_sound_cut(const MP4Sound *s, int64_t at, int64_t most, const uint8_t *piece, int64_t from, int64_t length, uint8_t *out);

#endif
