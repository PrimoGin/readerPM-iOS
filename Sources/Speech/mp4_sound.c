#include "mp4_sound.h"
#include <stdlib.h>
#include <string.h>

typedef struct { const uint8_t *p; size_t n; } Span;

struct MP4Sound {
    int64_t *place;  // chỗ của từng mẫu trong file
    uint32_t *bytes;
    int64_t *before; // số byte của dòng tiếng trước mẫu này; có count + 1 phần tử
    int64_t count;
    double start;
    int head;        // 7 khi phải thêm đầu ADTS
    int profile, rate, channels;
    const char *type;
};

static uint64_t num(const uint8_t *p, int n) {
    uint64_t v = 0;
    while (n--) v = v << 8 | *p++;
    return v;
}

/// Khối kế tiếp trong `in`; trả 0 khi hết hoặc hỏng.
static int next_box(Span *in, char type[5], Span *body) {
    if (in->n < 8) return 0;
    uint64_t size = num(in->p, 4), skip = 8;
    if (size == 1) {
        if (in->n < 16) return 0;
        size = num(in->p + 8, 8);
        skip = 16;
    } else if (size == 0) size = in->n;
    if (size < skip || size > in->n) return 0;
    memcpy(type, in->p + 4, 4);
    type[4] = 0;
    body->p = in->p + skip;
    body->n = (size_t)(size - skip);
    in->p += size;
    in->n -= (size_t)size;
    return 1;
}

static Span find(Span in, const char *want) {
    char type[5];
    Span body;
    while (next_box(&in, type, &body)) if (!strcmp(type, want)) return body;
    return (Span){ NULL, 0 };
}

/// Bảng có `size` byte mỗi dòng, số dòng nằm ở byte 4.
static uint32_t rows(Span t, size_t size) {
    if (!t.p || t.n < 8) return 0;
    uint64_t n = num(t.p + 4, 4);
    return n * size <= t.n - 8 ? (uint32_t)n : 0;
}

/// Đọc cấu hình AAC trong khối esds. 1 là AAC, 2 là MP3, 0 là không dùng được.
static int read_esds(Span d, MP4Sound *s) {
    if (d.n < 5) return 0;
    const uint8_t *p = d.p + 4, *end = d.p + d.n;
    int kind = 0;
    while (p + 2 <= end) {
        int tag = *p++;
        uint32_t len = 0;
        for (int i = 0; i < 4 && p < end; i++) {
            uint8_t b = *p++;
            len = len << 7 | (b & 0x7f);
            if (!(b & 0x80)) break;
        }
        if (tag == 3) {
            if (p + 3 > end) return 0;
            int flags = p[2];
            p += 3;
            if (flags & 0x80) p += 2;
            if (flags & 0x40) { if (p >= end) return 0; p += 1 + *p; }
            if (flags & 0x20) p += 2;
        } else if (tag == 4) {
            if (p + 13 > end) return 0;
            int type = p[0];
            if (type == 0x69 || type == 0x6b) return 2;
            kind = type == 0x40 || (type >= 0x66 && type <= 0x68);
            p += 13;
        } else if (tag == 5) {
            if (!kind || len < 2 || p + len > end) return 0;
            uint64_t bits = 0;
            int n = len < 8 ? (int)len : 8;
            for (int i = 0; i < 8; i++) bits = bits << 8 | (i < n ? p[i] : 0);
            int at = 0;
#define TAKE(k) ((int)((bits << at) >> (64 - (k))))
            int object = TAKE(5); at += 5;
            int rate = TAKE(4); at += 4;
            if (rate == 15) return 0; // tần số ghi tay, ADTS không diễn tả được
            int channels = TAKE(4); at += 4;
            if (object == 5 || object == 29) { // HE-AAC: phần lõi vẫn là AAC-LC
                if (TAKE(4) == 15) at += 24;
                at += 4;
                object = TAKE(5);
            }
#undef TAKE
            if (object < 1 || object > 4 || channels < 1 || channels > 7) return 0;
            s->profile = object - 1;
            s->rate = rate;
            s->channels = channels;
            return 1;
        } else {
            p += len;
        }
    }
    return 0;
}

static int read_format(Span stsd, MP4Sound *s) {
    if (stsd.n < 16 + 28) return 0;
    Span entries = { stsd.p + 8, stsd.n - 8 }, entry;
    char type[5];
    if (!next_box(&entries, type, &entry)) return 0;
    if (!strcmp(type, "ac-3") || !strcmp(type, "ec-3")) { s->type = "ac3"; return 1; }
    if (!strcmp(type, ".mp3")) { s->type = "mp3"; return 1; }
    if (strcmp(type, "mp4a")) return 0;
    // esds có thể nằm sâu trong khối "wave" (file MOV): tìm thẳng theo tên.
    for (size_t i = 28; i + 8 <= entry.n; i++) {
        if (memcmp(entry.p + i, "esds", 4)) continue;
        uint64_t size = i >= 4 ? num(entry.p + i - 4, 4) : 0;
        if (size < 12 || i - 4 + size > entry.n) continue;
        int kind = read_esds((Span){ entry.p + i + 4, (size_t)size - 8 }, s);
        if (kind == 1) { s->type = "aac"; s->head = 7; }
        if (kind == 2) s->type = "mp3";
        return kind;
    }
    return 0;
}

static MP4Sound *read_track(Span trak, double movie_scale, double from) {
    Span mdia = find(trak, "mdia"), mdhd = find(mdia, "mdhd"), stbl = find(find(mdia, "minf"), "stbl");
    if (!mdhd.p || mdhd.n < 24 || !stbl.p) return NULL;
    double scale = (double)num(mdhd.p + (mdhd.p[0] == 1 ? 20 : 12), 4);
    Span stsz = find(stbl, "stsz"), stsc = find(stbl, "stsc"), stts = find(stbl, "stts"), stco = find(stbl, "stco");
    size_t wide = 4;
    if (!stco.p) { stco = find(stbl, "co64"); wide = 8; }
    uint32_t chunks = rows(stco, wide), runs = rows(stsc, 12), times = rows(stts, 8);
    if (scale <= 0 || !stsz.p || stsz.n < 12 || !chunks || !runs || !times) return NULL;
    uint32_t same = (uint32_t)num(stsz.p + 4, 4);
    int64_t all = (int64_t)num(stsz.p + 8, 4);
    if (all <= 0 || all > 50000000 || (!same && (uint64_t)all * 4 > stsz.n - 12)) return NULL;

    // Danh sách chỉnh sửa: khoảng trống ở đầu, và phần đầu bị cắt (độ trễ của bộ nén).
    double shift = 0;
    Span elst = find(find(trak, "edts"), "elst");
    if (elst.p && elst.n >= 8) {
        size_t row = elst.p[0] == 1 ? 20 : 12;
        uint32_t n = rows(elst, row);
        for (uint32_t i = 0; i < n; i++) {
            const uint8_t *e = elst.p + 8 + i * row;
            int64_t length = row == 20 ? (int64_t)num(e, 8) : (int64_t)num(e, 4);
            int64_t media = row == 20 ? (int64_t)num(e + 8, 8) : (int32_t)num(e + 4, 4);
            if (media < 0) { if (movie_scale > 0) shift += (double)length / movie_scale; continue; }
            shift -= (double)media / scale;
            break;
        }
    }

    // Mẫu đầu tiên cần lấy.
    int64_t first = 0, spent = 0, at = 0;
    double start = shift;
    for (uint32_t i = 0; i < times; i++) {
        int64_t n = (int64_t)num(stts.p + 8 + i * 8, 4), step = (int64_t)num(stts.p + 12 + i * 8, 4);
        int64_t k = step > 0 ? (int64_t)(((from - shift) * scale - (double)spent) / (double)step) : n;
        if (k < 0) k = 0;
        int done = k < n;
        if (k > n) k = n;
        first = at + k;
        start = (double)(spent + k * step) / scale + shift;
        if (done) break;
        at += n;
        spent += n * step;
    }
    if (first >= all) return NULL;

    MP4Sound *s = calloc(1, sizeof *s);
    if (!s) return NULL;
    s->start = start > 0 ? start : 0;
    s->count = all - first;
    s->place = malloc((size_t)s->count * sizeof *s->place);
    s->bytes = malloc((size_t)s->count * sizeof *s->bytes);
    s->before = malloc((size_t)(s->count + 1) * sizeof *s->before);
    if (!s->place || !s->bytes || !s->before || !read_format(find(stbl, "stsd"), s)) { mp4_sound_free(s); return NULL; }

    int64_t sample = 0;
    uint32_t run = 0;
    for (uint32_t c = 0; c < chunks && sample < all; c++) {
        while (run + 1 < runs && num(stsc.p + 8 + (run + 1) * 12, 4) <= c + 1) run++;
        int64_t in_chunk = (int64_t)num(stsc.p + 12 + run * 12, 4), spot = (int64_t)num(stco.p + 8 + c * wide, (int)wide);
        for (int64_t k = 0; k < in_chunk && sample < all; k++, sample++) {
            uint32_t bytes = same ? same : (uint32_t)num(stsz.p + 12 + sample * 4, 4);
            if (sample >= first) {
                s->place[sample - first] = spot;
                s->bytes[sample - first] = bytes;
            }
            spot += bytes;
        }
    }
    if (sample <= first) { mp4_sound_free(s); return NULL; }
    s->count = sample - first; // bảng khối ngắn hơn bảng mẫu thì lấy phần có thật
    s->before[0] = 0;
    for (int64_t i = 0; i < s->count; i++) s->before[i + 1] = s->before[i] + s->bytes[i] + s->head;
    return s;
}

MP4Sound *mp4_sound_new(const uint8_t *moov, size_t size, int track, double from) {
    Span all = { moov, size }, in = all, body, mvhd = find(all, "mvhd");
    char type[5];
    if (find(all, "mvex").p) return NULL; // file cắt mảnh: bảng nằm rải rác
    double scale = mvhd.p && mvhd.n >= 24 ? (double)num(mvhd.p + (mvhd.p[0] == 1 ? 20 : 12), 4) : 0;
    MP4Sound *fallback = NULL;
    while (next_box(&in, type, &body)) {
        if (strcmp(type, "trak")) continue;
        Span hdlr = find(find(body, "mdia"), "hdlr"), tkhd = find(body, "tkhd");
        if (!hdlr.p || hdlr.n < 12 || memcmp(hdlr.p + 8, "soun", 4)) continue;
        int id = tkhd.p && tkhd.n >= 24 ? (int)num(tkhd.p + (tkhd.p[0] == 1 ? 20 : 12), 4) : 0;
        if (track >= 0 && id != track) continue;
        fallback = read_track(body, scale, from);
        if (fallback || track >= 0) break;
    }
    return fallback;
}

void mp4_sound_free(MP4Sound *s) {
    if (!s) return;
    free(s->place);
    free(s->bytes);
    free(s->before);
    free(s);
}

double mp4_sound_start(const MP4Sound *s) { return s->start; }
int64_t mp4_sound_size(const MP4Sound *s) { return s->before[s->count]; }
const char *mp4_sound_type(const MP4Sound *s) { return s->type; }

/// Mẫu chứa byte `at` của dòng tiếng.
static int64_t sample_at(const MP4Sound *s, int64_t at) {
    int64_t low = 0, high = s->count;
    while (high - low > 1) {
        int64_t mid = (low + high) / 2;
        if (s->before[mid] <= at) low = mid; else high = mid;
    }
    return low;
}

/// Các mẫu đọc chung một lần: nằm gần nhau trong file (hình xen giữa không quá 256 KB) và cả khúc không quá 4 MB.
static int64_t last_sample(const MP4Sound *s, int64_t first, int64_t at, int64_t most) {
    int64_t last = first;
    while (last + 1 < s->count && s->before[last + 1] < at + most) {
        int64_t end = s->place[last] + s->bytes[last], next = s->place[last + 1];
        if (next < end || next - end > 262144 || next + s->bytes[last + 1] - s->place[first] > 4194304) break;
        last++;
    }
    return last;
}

int mp4_sound_need(const MP4Sound *s, int64_t at, int64_t most, int64_t *from, int64_t *to) {
    if (at < 0 || at >= mp4_sound_size(s)) return 0;
    int64_t first = sample_at(s, at), last = last_sample(s, first, at, most);
    *from = s->place[first];
    *to = s->place[last] + s->bytes[last] - 1;
    if (*to < *from) *to = *from; // mẫu rỗng
    return 1;
}

int64_t mp4_sound_cut(const MP4Sound *s, int64_t at, int64_t most, const uint8_t *piece, int64_t from, int64_t length, uint8_t *out) {
    if (at < 0 || at >= mp4_sound_size(s)) return 0;
    int64_t first = sample_at(s, at), last = last_sample(s, first, at, most), wrote = 0;
    for (int64_t i = first; i <= last; i++) {
        uint8_t head[7];
        uint32_t whole = s->bytes[i] + 7;
        if (s->head) {
            head[0] = 0xff;
            head[1] = 0xf1;
            head[2] = (uint8_t)(s->profile << 6 | s->rate << 2 | s->channels >> 2);
            head[3] = (uint8_t)((s->channels & 3) << 6 | whole >> 11);
            head[4] = (uint8_t)(whole >> 3);
            head[5] = (uint8_t)(whole << 5 | 0x1f);
            head[6] = 0xfc;
        }
        int64_t offset = s->place[i] - from;
        if (offset < 0 || offset + s->bytes[i] > length) return -1;
        int64_t skip = i == first ? at - s->before[i] : 0;
        for (int64_t k = skip; k < s->head && wrote < most; k++) out[wrote++] = head[k];
        int64_t inner = skip > s->head ? skip - s->head : 0, n = s->bytes[i] - inner;
        if (n > most - wrote) n = most - wrote;
        if (n > 0) { memcpy(out + wrote, piece + offset + inner, (size_t)n); wrote += n; }
    }
    return wrote;
}
