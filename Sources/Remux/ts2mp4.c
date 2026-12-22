// MPEG-TS sang MP4, chỉ đổi vỏ. Hình: H.264, HEVC. Tiếng: AAC (ADTS), MP3.
// Chịu được nhiều mẩu HLS nối lại: đồng hồ nhảy hoặc về 0 giữa chừng, PID đổi, rác giữa các mẩu, chèn quảng cáo.
#include "ts2mp4.h"
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define PKT 188
#define MAX_TRACKS 9
#define MAX_ENTRIES 64
#define MAX_UNIT (64u << 20)
#define WRAP (1LL << 33)

enum { H264 = 1, HEVC, AAC, MP3 };

typedef struct { uint8_t *p; size_t n, cap; } buf;
typedef struct { uint32_t size, dur; int32_t cts; uint32_t key; } sample;
typedef struct { uint64_t at; uint32_t count, entry; } chunk;

typedef struct {
    int codec, file;
    uint32_t scale;
    sample *s; size_t ns, cs;
    chunk *c; size_t nc, cc;
    buf pending; uint32_t pcount; uint64_t pdur; uint32_t entry, pentry;
    buf entries[MAX_ENTRIES]; uint32_t nentries;
    uint32_t width, height;
    // đồng hồ, đơn vị 1/90000 giây
    int has; int64_t raw, offset, expected, start, last;
    int64_t firstPts; uint64_t total, skip;
    // PES đang gom
    buf pes; int pid;
    // hình
    buf unit; int hasTime; int64_t pts, dts;
    buf vps[16], sps[32], pps[256]; const buf *activeSps;
    // tiếng
    buf es;
} track;

typedef struct {
    FILE *f; int64_t size, at; int eof, index;
    uint8_t b[PKT * 512]; size_t n, pos;
    int pmt; int8_t map[8192];
    buf section[2];
    uint8_t *lastPkt[8192];
    int known; // đã thấy danh sách luồng
} input;

typedef struct {
    track t[MAX_TRACKS]; int nt;
    input in[2]; int nin;
    FILE *out; uint64_t pos;
    int err;
} mux;

// ---- bộ nhớ

static int reserve(mux *m, buf *b, size_t more) {
    if (m->err) return 0;
    if (b->n + more > b->cap) {
        size_t cap = b->cap ? b->cap : 256;
        while (cap < b->n + more) cap *= 2;
        uint8_t *p = realloc(b->p, cap);
        if (!p) { m->err = TS2MP4_MEMORY; return 0; }
        b->p = p; b->cap = cap;
    }
    return 1;
}
static void put(mux *m, buf *b, const void *d, size_t n) {
    if (n && reserve(m, b, n)) { memcpy(b->p + b->n, d, n); b->n += n; }
}
static void p8(mux *m, buf *b, uint32_t v) { uint8_t x = (uint8_t)v; put(m, b, &x, 1); }
static void p16(mux *m, buf *b, uint32_t v) { p8(m, b, v >> 8); p8(m, b, v); }
static void p32(mux *m, buf *b, uint32_t v) { p16(m, b, v >> 16); p16(m, b, v); }
static void p64(mux *m, buf *b, uint64_t v) { p32(m, b, (uint32_t)(v >> 32)); p32(m, b, (uint32_t)v); }
static void zeros(mux *m, buf *b, int n) { while (n-- > 0) p8(m, b, 0); }
static size_t box(mux *m, buf *b, const char *name) { size_t at = b->n; p32(m, b, 0); put(m, b, name, 4); return at; }
static size_t fullbox(mux *m, buf *b, const char *name, uint32_t flags) { size_t at = box(m, b, name); p32(m, b, flags); return at; }
static void end(mux *m, buf *b, size_t at) {
    if (m->err) return;
    uint32_t n = (uint32_t)(b->n - at);
    b->p[at] = (uint8_t)(n >> 24); b->p[at + 1] = (uint8_t)(n >> 16); b->p[at + 2] = (uint8_t)(n >> 8); b->p[at + 3] = (uint8_t)n;
}
static int same(const buf *a, const uint8_t *p, size_t n) { return a->n == n && (n == 0 || !memcmp(a->p, p, n)); }
static void set(mux *m, buf *b, const uint8_t *p, size_t n) { b->n = 0; put(m, b, p, n); }

// ---- ghi file

static void emit(mux *m, const void *d, size_t n) {
    if (m->err || !n) return;
    if (fwrite(d, 1, n, m->out) != n) { m->err = TS2MP4_IO; return; }
    m->pos += n;
}

static void flushChunk(mux *m, track *t) {
    if (!t->pcount || m->err) return;
    if (t->nc == t->cc) {
        size_t cap = t->cc ? t->cc * 2 : 256;
        chunk *c = realloc(t->c, cap * sizeof *c);
        if (!c) { m->err = TS2MP4_MEMORY; return; }
        t->c = c; t->cc = cap;
    }
    t->c[t->nc++] = (chunk){ m->pos, t->pcount, t->pentry };
    emit(m, t->pending.p, t->pending.n);
    t->pending.n = 0; t->pcount = 0; t->pdur = 0;
}

static void addSample(mux *m, track *t, const uint8_t *d, size_t n, uint32_t dur, int32_t cts, int key) {
    if (m->err) return;
    if (t->pcount && (t->pentry != t->entry || t->pdur > t->scale / 2 || t->pending.n + n > (4u << 20))) flushChunk(m, t);
    if (t->ns == t->cs) {
        size_t cap = t->cs ? t->cs * 2 : 1024;
        sample *s = realloc(t->s, cap * sizeof *s);
        if (!s) { m->err = TS2MP4_MEMORY; return; }
        t->s = s; t->cs = cap;
    }
    t->s[t->ns++] = (sample){ (uint32_t)n, dur, cts, (uint32_t)key };
    t->pentry = t->entry;
    put(m, &t->pending, d, n);
    t->pcount++; t->pdur += dur;
}

// ---- đồng hồ

static int64_t distance(int64_t a, int64_t b) { return a > b ? a - b : b - a; }

/// Đổi mốc 33 bit của luồng ra đồng hồ liền mạch. Mốc nhảy (nối mẩu, quảng cáo) thì nối tiếp vào chỗ đang tới,
/// và các luồng dùng chung một độ dời để hình với tiếng không lệch.
static int64_t clockTime(mux *m, track *t, int64_t stamp) {
    int64_t near = stamp;
    track *other = NULL;
    for (int i = 0; i < m->nt; i++) if (&m->t[i] != t && m->t[i].has) { other = &m->t[i]; break; }
    if (t->has) near = t->raw; else if (other) near = other->raw;
    int64_t d = (stamp - near) % WRAP;
    if (d < -WRAP / 2) d += WRAP;
    if (d >= WRAP / 2) d -= WRAP;
    int64_t un = near + d;
    t->raw = un;
    if (!t->has) {
        t->has = 1;
        t->offset = other ? other->offset : 0;
        int64_t v = un + t->offset;
        if (other && distance(v, other->expected) > 900000) { t->offset = other->expected - un; v = other->expected; }
        return v;
    }
    int64_t v = un + t->offset;
    if (distance(v, t->expected) < 90000) return v;
    for (int i = 0; i < m->nt; i++) {
        track *o = &m->t[i];
        // Luồng này nghỉ một đoạn thật (mất tiếng vài giây), đồng hồ chung vẫn chạy.
        if (o != t && o->has && o->offset == t->offset && v > t->last && distance(v, o->expected) < 90000) return v;
    }
    for (int i = 0; i < m->nt; i++) {
        track *o = &m->t[i];
        if (o != t && o->has && o->offset != t->offset && distance(un + o->offset, t->expected) < 270000) { t->offset = o->offset; return un + t->offset; }
    }
    t->offset = t->expected - un;
    return t->expected;
}

// ---- đọc bit

typedef struct { const uint8_t *p; size_t n, bit; } bits;
static uint32_t u(bits *b, int n) {
    uint32_t v = 0;
    while (n-- > 0) {
        uint32_t x = b->bit / 8 < b->n ? (b->p[b->bit / 8] >> (7 - b->bit % 8)) & 1 : 0;
        b->bit++; v = (v << 1) | x;
    }
    return v;
}
static uint32_t ue(bits *b) {
    int z = 0;
    while (z < 32 && b->bit / 8 < b->n && !u(b, 1)) z++;
    if (z >= 32) return 0;
    return ((uint32_t)1 << z) - 1 + u(b, z);
}
static int32_t se(bits *b) { uint32_t v = ue(b); return v & 1 ? (int32_t)((v + 1) / 2) : -(int32_t)(v / 2); }

/// Bỏ byte 03 chèn chống trùng mã.
static size_t unescape(const uint8_t *p, size_t n, uint8_t *o, size_t room) {
    size_t k = 0; int z = 0;
    for (size_t i = 0; i < n && k < room; i++) {
        if (z >= 2 && p[i] == 3) { z = 0; continue; }
        z = p[i] ? 0 : z + 1;
        o[k++] = p[i];
    }
    return k;
}

typedef struct { uint32_t w, h, sarW, sarH, chroma, luma, chromaDepth, id, layers, nested; uint8_t ptl[12]; int ok; } spsInfo;

static void skipScaling(bits *b, int size) {
    int last = 8, next = 8;
    for (int i = 0; i < size; i++) {
        if (next) next = (last + se(b) + 256) & 255;
        last = next ? next : last;
    }
}

static spsInfo readAvcSps(const uint8_t *nal, size_t n) {
    static const uint8_t sar[17][2] = {{1,1},{1,1},{12,11},{10,11},{16,11},{40,33},{24,11},{20,11},{32,11},{80,33},{18,11},{15,11},{64,33},{160,99},{4,3},{3,2},{2,1}};
    uint8_t r[1024];
    bits b = { r, unescape(nal, n, r, sizeof r), 8 };
    spsInfo s = { .sarW = 1, .sarH = 1, .chroma = 1, .luma = 8, .chromaDepth = 8 };
    uint32_t profile = u(&b, 8);
    u(&b, 16);
    s.id = ue(&b);
    int separate = 0;
    if (profile == 100 || profile == 110 || profile == 122 || profile == 244 || profile == 44 || profile == 83 || profile == 86
        || profile == 118 || profile == 128 || profile == 138 || profile == 139 || profile == 134) {
        s.chroma = ue(&b);
        if (s.chroma == 3) separate = (int)u(&b, 1);
        s.luma = 8 + ue(&b); s.chromaDepth = 8 + ue(&b);
        u(&b, 1);
        if (u(&b, 1)) for (int i = 0; i < (s.chroma == 3 ? 12 : 8); i++) if (u(&b, 1)) skipScaling(&b, i < 6 ? 16 : 64);
    }
    ue(&b);
    uint32_t poc = ue(&b);
    if (poc == 0) ue(&b);
    else if (poc == 1) {
        u(&b, 1); se(&b); se(&b);
        uint32_t k = ue(&b);
        for (uint32_t i = 0; i < k && i < 256; i++) se(&b);
    }
    ue(&b); u(&b, 1);
    uint32_t w = ue(&b) + 1, h = ue(&b) + 1, frames = u(&b, 1);
    if (!frames) u(&b, 1);
    u(&b, 1);
    if (w > 1024 || h > 1024) return s;
    w *= 16; h *= 16 * (2 - frames);
    if (u(&b, 1)) {
        uint32_t l = ue(&b), rr = ue(&b), t = ue(&b), bo = ue(&b);
        uint32_t cx = (s.chroma == 1 || s.chroma == 2) && !separate ? 2 : 1;
        uint32_t cy = (s.chroma == 1 && !separate ? 2 : 1) * (2 - frames);
        if ((uint64_t)(l + (uint64_t)rr) * cx < w && (uint64_t)(t + (uint64_t)bo) * cy < h) { w -= (l + rr) * cx; h -= (t + bo) * cy; }
    }
    if (u(&b, 1) && u(&b, 1)) {
        uint32_t idc = u(&b, 8);
        if (idc == 255) { s.sarW = u(&b, 16); s.sarH = u(&b, 16); }
        else if (idc < 17) { s.sarW = sar[idc][0]; s.sarH = sar[idc][1]; }
        if (!s.sarW || !s.sarH) s.sarW = s.sarH = 1;
    }
    s.w = w; s.h = h;
    s.ok = b.bit <= b.n * 8 && s.id < 32 && s.chroma <= 3 && s.luma <= 14 && s.chromaDepth <= 14;
    return s;
}

static spsInfo readHevcSps(const uint8_t *nal, size_t n) {
    uint8_t r[1024];
    bits b = { r, unescape(nal, n, r, sizeof r), 16 };
    spsInfo s = { .sarW = 1, .sarH = 1 };
    u(&b, 4);
    uint32_t sub = u(&b, 3);
    s.layers = sub + 1; s.nested = u(&b, 1);
    for (int i = 0; i < 12; i++) s.ptl[i] = (uint8_t)u(&b, 8);
    uint32_t has[8] = {0};
    if (sub > 6) return s;
    for (uint32_t i = 0; i < sub; i++) has[i] = u(&b, 2);
    if (sub) for (uint32_t i = sub; i < 8; i++) u(&b, 2);
    for (uint32_t i = 0; i < sub; i++) {
        if (has[i] & 2) b.bit += 88;
        if (has[i] & 1) b.bit += 8;
    }
    s.id = ue(&b);
    s.chroma = ue(&b);
    int separate = s.chroma == 3 ? (int)u(&b, 1) : 0;
    s.w = ue(&b); s.h = ue(&b);
    if (u(&b, 1)) {
        uint32_t l = ue(&b), rr = ue(&b), t = ue(&b), bo = ue(&b);
        uint32_t cx = (s.chroma == 1 || s.chroma == 2) && !separate ? 2 : 1, cy = s.chroma == 1 && !separate ? 2 : 1;
        if ((l + (uint64_t)rr) * cx < s.w && (t + (uint64_t)bo) * cy < s.h) { s.w -= (l + rr) * cx; s.h -= (t + bo) * cy; }
    }
    s.luma = 8 + ue(&b); s.chromaDepth = 8 + ue(&b);
    s.ok = b.bit <= b.n * 8 && s.id < 16 && s.chroma <= 3 && s.w && s.h && s.w <= 16384 && s.h <= 16384 && s.luma <= 16 && s.chromaDepth <= 16;
    return s;
}

// ---- mô tả kiểu hình, tiếng (stsd)

static uint32_t useEntry(mux *m, track *t, buf *e) {
    uint32_t i = 0;
    for (; i < t->nentries; i++) if (same(&t->entries[i], e->p, e->n)) break;
    if (i == t->nentries) {
        if (i == MAX_ENTRIES) { m->err = m->err ? m->err : TS2MP4_UNSUPPORTED; free(e->p); return 0; }
        t->entries[t->nentries++] = *e;
    } else free(e->p);
    return i;
}

static void videoHead(mux *m, buf *e, uint32_t w, uint32_t h) {
    zeros(m, e, 6); p16(m, e, 1); zeros(m, e, 16);
    p16(m, e, w); p16(m, e, h);
    p32(m, e, 0x480000); p32(m, e, 0x480000); p32(m, e, 0); p16(m, e, 1);
    zeros(m, e, 32); p16(m, e, 24); p16(m, e, 0xffff);
}

static void nalList(mux *m, buf *e, const buf *list, int n) {
    for (int i = 0; i < n; i++) if (list[i].n) { p16(m, e, (uint32_t)list[i].n); put(m, e, list[i].p, list[i].n); }
}
static uint32_t filled(const buf *list, int n) { uint32_t k = 0; for (int i = 0; i < n; i++) k += list[i].n > 0; return k; }

/// Cập nhật mô tả theo SPS, PPS đang dùng. Trả về 0 nếu chưa đủ.
static int videoEntry(mux *m, track *t) {
    if (!t->activeSps || !t->activeSps->n || !filled(t->pps, 256)) return 0;
    const uint8_t *sps = t->activeSps->p;
    spsInfo s = t->codec == H264 ? readAvcSps(sps, t->activeSps->n) : readHevcSps(sps, t->activeSps->n);
    if (!s.ok || t->activeSps->n < 4) return 0;
    buf e = {0};
    size_t at;
    if (t->codec == H264) {
        uint32_t ns = filled(t->sps, 32), np = filled(t->pps, 256);
        if (ns > 31 || np > 255) return 0;
        at = box(m, &e, "avc1");
        videoHead(m, &e, s.w, s.h);
        size_t c = box(m, &e, "avcC");
        p8(m, &e, 1); put(m, &e, sps + 1, 3); p8(m, &e, 0xff);
        p8(m, &e, 0xe0 | ns); nalList(m, &e, t->sps, 32);
        p8(m, &e, np); nalList(m, &e, t->pps, 256);
        if (sps[1] == 100 || sps[1] == 110 || sps[1] == 122 || sps[1] == 144) {
            p8(m, &e, 0xfc | s.chroma); p8(m, &e, 0xf8 | (s.luma - 8)); p8(m, &e, 0xf8 | (s.chromaDepth - 8)); p8(m, &e, 0);
        }
        end(m, &e, c);
        if (s.sarW != s.sarH) { size_t q = box(m, &e, "pasp"); p32(m, &e, s.sarW); p32(m, &e, s.sarH); end(m, &e, q); }
    } else {
        if (!filled(t->vps, 16)) return 0;
        at = box(m, &e, "hvc1");
        videoHead(m, &e, s.w, s.h);
        size_t c = box(m, &e, "hvcC");
        p8(m, &e, 1); put(m, &e, s.ptl, 12);
        p16(m, &e, 0xf000); p8(m, &e, 0xfc); p8(m, &e, 0xfc | s.chroma);
        p8(m, &e, 0xf8 | (s.luma - 8)); p8(m, &e, 0xf8 | (s.chromaDepth - 8));
        p16(m, &e, 0); p8(m, &e, (s.layers << 3) | (s.nested << 2) | 3);
        p8(m, &e, 3);
        p8(m, &e, 0x80 | 32); p16(m, &e, filled(t->vps, 16)); nalList(m, &e, t->vps, 16);
        p8(m, &e, 0x80 | 33); p16(m, &e, filled(t->sps, 32)); nalList(m, &e, t->sps, 32);
        p8(m, &e, 0x80 | 34); p16(m, &e, filled(t->pps, 256)); nalList(m, &e, t->pps, 256);
        end(m, &e, c);
    }
    end(m, &e, at);
    if (m->err) { free(e.p); return 0; }
    if (!t->nentries) { t->width = (uint32_t)((uint64_t)s.w * s.sarW / s.sarH); t->height = s.h; }
    t->entry = useEntry(m, t, &e);
    return 1;
}

static void audioEntry(mux *m, track *t, uint32_t rate, uint32_t channels, int object, const uint8_t *config, size_t n) {
    buf e = {0};
    size_t at = box(m, &e, "mp4a");
    zeros(m, &e, 6); p16(m, &e, 1); zeros(m, &e, 8);
    p16(m, &e, channels); p16(m, &e, 16); p32(m, &e, 0); p32(m, &e, rate << 16);
    size_t c = fullbox(m, &e, "esds", 0);
    uint32_t inner = 13 + (n ? 2 + (uint32_t)n : 0);
    p8(m, &e, 3); p8(m, &e, 3 + 2 + inner + 3); p16(m, &e, 0); p8(m, &e, 0);
    p8(m, &e, 4); p8(m, &e, inner); p8(m, &e, (uint32_t)object); p8(m, &e, 0x15); zeros(m, &e, 11);
    if (n) { p8(m, &e, 5); p8(m, &e, (uint32_t)n); put(m, &e, config, n); }
    p8(m, &e, 6); p8(m, &e, 1); p8(m, &e, 2);
    end(m, &e, c); end(m, &e, at);
    if (m->err) { free(e.p); return; }
    if (!t->scale) t->scale = rate;
    t->entry = useEntry(m, t, &e);
}

// ---- hình

/// Một khung hình đã đủ: đổi mã bắt đầu 00 00 01 thành độ dài, ghi thành một mẫu.
static void finishUnit(mux *m, track *t) {
    buf *in = &t->unit;
    if (!in->n || !t->hasTime || m->err) { in->n = 0; return; }
    buf o = {0};
    int key = 0, picture = 0, hasSps = 0;
    size_t i = 0, n = in->n;
    const uint8_t *p = in->p;
    while (i + 3 <= n && !(p[i] == 0 && p[i + 1] == 0 && p[i + 2] == 1)) i++;
    while (i + 3 < n) {
        size_t a = i + 3, z = a;
        while (z + 3 <= n && !(p[z] == 0 && p[z + 1] == 0 && p[z + 2] <= 1)) z++;
        if (z + 3 > n) z = n;
        size_t next = z;
        while (next + 3 <= n && !(p[next] == 0 && p[next + 1] == 0 && p[next + 2] == 1)) next++;
        if (next + 3 > n) next = n;
        while (z > a && p[z - 1] == 0) z--;
        size_t len = z - a;
        const uint8_t *d = p + a;
        i = next;
        if (len < 2) continue;
        if (t->codec == H264) {
            int type = d[0] & 31;
            uint8_t r[64];
            bits b = { r, unescape(d, len < 60 ? len : 60, r, sizeof r), 8 };
            if (type == 7) {
                spsInfo s = readAvcSps(d, len);
                if (!s.ok || len > 1000) continue;
                if (!same(&t->sps[s.id], d, len)) set(m, &t->sps[s.id], d, len);
                t->activeSps = &t->sps[s.id]; hasSps = 1;
            } else if (type == 8) {
                uint32_t id = ue(&b);
                if (id < 256 && len < 60000 && !same(&t->pps[id], d, len)) set(m, &t->pps[id], d, len);
            } else if (type == 5) { key = 1; picture = 1; }
            else if (type >= 1 && type <= 4) picture = 1;
            else if (type == 6 && r[1] == 6) key = 1; // điểm vào lại (open GOP)
            else if (type == 9 || type == 12) continue;
        } else {
            int type = (d[0] >> 1) & 63;
            uint8_t r[64];
            bits b = { r, unescape(d, len < 60 ? len : 60, r, sizeof r), 16 };
            if (type == 32) {
                uint32_t id = u(&b, 4);
                if (len < 60000 && !same(&t->vps[id], d, len)) set(m, &t->vps[id], d, len);
            } else if (type == 33) {
                spsInfo s = readHevcSps(d, len);
                if (!s.ok || len > 1000) continue;
                if (!same(&t->sps[s.id], d, len)) set(m, &t->sps[s.id], d, len);
                t->activeSps = &t->sps[s.id]; hasSps = 1;
            } else if (type == 34) {
                uint32_t id = ue(&b);
                if (id < 64 && len < 60000 && !same(&t->pps[id], d, len)) set(m, &t->pps[id], d, len);
            } else if (type >= 16 && type <= 21) { key = 1; picture = 1; }
            else if (type < 16) picture = 1;
            else if (type == 35 || type == 38) continue;
        }
        p32(m, &o, (uint32_t)len); put(m, &o, d, len);
    }
    in->n = 0;
    int ready = t->nentries > 0;
    if (picture && (key || hasSps || !ready) && (key || hasSps)) ready = videoEntry(m, t) || ready;
    if (!picture || !ready || m->err) { free(o.p); return; }

    int64_t dts = clockTime(m, t, t->dts);
    int64_t cts = (t->pts - t->dts) % WRAP;
    if (cts < -WRAP / 2) cts += WRAP;
    if (cts < 0 || cts > 900000) cts = 0;
    if (t->ns) {
        if (dts <= t->last) dts = t->last + 1;
        uint32_t dur = (uint32_t)(dts - t->last);
        t->s[t->ns - 1].dur = dur;
        t->total += dur;
    } else {
        t->start = dts;
        t->firstPts = dts + cts;
    }
    if (t->ns < 64 && dts + cts < t->firstPts) t->firstPts = dts + cts;
    uint32_t guess = t->ns ? t->s[t->ns - 1].dur : 3600;
    if (guess > 90000) guess = 3600;
    addSample(m, t, o.p, o.n, guess, (int32_t)cts, key);
    t->last = dts;
    t->expected = dts + guess;
    free(o.p);
}

static void videoData(mux *m, track *t, const uint8_t *d, size_t n, int hasTime, int64_t pts, int64_t dts) {
    if (hasTime) {
        // Phần trước mã bắt đầu đầu tiên còn thuộc khung trước.
        size_t i = 0;
        while (i + 3 <= n && !(d[i] == 0 && d[i + 1] == 0 && d[i + 2] == 1)) i++;
        if (i + 3 > n) i = n;
        if (i && t->unit.n) put(m, &t->unit, d, i);
        finishUnit(m, t);
        t->hasTime = 1; t->pts = pts; t->dts = dts;
        d += i; n -= i;
    }
    if (t->unit.n + n > MAX_UNIT) { m->err = TS2MP4_UNSUPPORTED; return; }
    put(m, &t->unit, d, n);
}

// ---- tiếng

static void audioTime(mux *m, track *t, int64_t pts) {
    int first = !t->has;
    int64_t v = clockTime(m, t, pts);
    if (first) { t->start = t->firstPts = t->expected = v; t->last = v - 1; return; }
    int64_t gap = v - t->expected;
    if (distance(gap, 0) <= 9000) return;
    int64_t units = gap * t->scale / 90000;
    if (units > 0) {
        if (t->ns) { t->s[t->ns - 1].dur += (uint32_t)units; t->total += (uint64_t)units; t->skip = 0; }
        else t->start = t->firstPts = v;
        t->expected = v;
    } else t->skip = (uint64_t)-units;
}

static void audioFrame(mux *m, track *t, const uint8_t *d, size_t n, uint32_t samples, uint32_t rate) {
    if (!t->has || !t->scale) return;
    uint32_t dur = rate == t->scale ? samples : (uint32_t)((uint64_t)samples * t->scale / rate);
    if (t->skip) { t->skip = t->skip > dur ? t->skip - dur : 0; return; }
    addSample(m, t, d, n, dur, 0, 1);
    t->total += dur;
    t->last = t->expected;
    t->expected = t->start + (int64_t)(t->total * 90000 / t->scale);
}

static void audioData(mux *m, track *t, const uint8_t *d, size_t n, int hasTime, int64_t pts) {
    static const uint32_t rates[13] = {96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350};
    static const uint16_t kbps1[15] = {0,32,40,48,56,64,80,96,112,128,160,192,224,256,320};
    static const uint16_t kbps2[15] = {0,8,16,24,32,40,48,56,64,80,96,112,128,144,160};
    size_t mark = t->es.n, i = 0;
    put(m, &t->es, d, n);
    const uint8_t *p = t->es.p;
    size_t all = t->es.n;
    while (!m->err && i + 7 <= all) {
        size_t len = 0, head = 0;
        uint32_t samples = 0, rate = 0, channels = 0;
        uint8_t config[2] = {0};
        if (t->codec == AAC && p[i] == 0xff && (p[i + 1] & 0xf6) == 0xf0) {
            uint32_t sf = (p[i + 2] >> 2) & 15;
            channels = (uint32_t)((p[i + 2] & 1) << 2 | p[i + 3] >> 6);
            len = (size_t)(p[i + 3] & 3) << 11 | (size_t)p[i + 4] << 3 | p[i + 5] >> 5;
            head = p[i + 1] & 1 ? 7 : 9;
            samples = 1024 * ((p[i + 6] & 3) + 1u);
            if (sf < 13 && len > head) {
                rate = rates[sf];
                uint32_t object = (uint32_t)(p[i + 2] >> 6) + 1;
                config[0] = (uint8_t)(object << 3 | sf >> 1); config[1] = (uint8_t)(sf << 7 | channels << 3);
            } else len = 0;
        } else if (t->codec == MP3 && p[i] == 0xff && (p[i + 1] & 0xe6) == 0xe2) {
            static const uint32_t mul[3][4] = {{11025, 0, 22050, 44100}, {12000, 0, 24000, 48000}, {8000, 0, 16000, 32000}};
            uint32_t ver = (p[i + 1] >> 3) & 3, br = p[i + 2] >> 4, sr = (p[i + 2] >> 2) & 3;
            if (ver != 1 && br > 0 && br < 15 && sr < 3) {
                rate = mul[sr][ver];
                samples = ver == 3 ? 1152 : 576;
                len = (ver == 3 ? 144000u * kbps1[br] : 72000u * kbps2[br]) / rate + ((p[i + 2] >> 1) & 1);
                channels = p[i + 3] >> 6 == 3 ? 1 : 2;
            }
        }
        if (!len) { i++; continue; }
        if (i + len > all) break;
        // Khung thật thì ngay sau nó là khung kế.
        if (i + len + 1 < all && !(p[i + len] == 0xff && (p[i + len + 1] & 0xe0) == 0xe0)) { i++; continue; }
        if (t->codec == AAC && !channels) { m->err = TS2MP4_UNSUPPORTED; return; }
        uint32_t shown = channels == 7 ? 8 : channels;
        audioEntry(m, t, rate, shown, t->codec == AAC ? 0x40 : 0x6b, config, t->codec == AAC ? 2 : 0);
        if (hasTime && i >= mark) { audioTime(m, t, pts); hasTime = 0; }
        audioFrame(m, t, p + i + head, len - head, samples, rate);
        i += len;
    }
    if (m->err) return;
    if (hasTime && !t->ns && t->scale && !t->has) audioTime(m, t, pts);
    if (i > t->es.n) i = t->es.n;
    memmove(t->es.p, t->es.p + i, t->es.n - i);
    t->es.n -= i;
}

// ---- TS

static int64_t stamp(const uint8_t *p) {
    return (int64_t)((p[0] >> 1) & 7) << 30 | (int64_t)p[1] << 22 | (int64_t)(p[2] >> 1) << 15 | (int64_t)p[3] << 7 | p[4] >> 1;
}

static void finishPes(mux *m, track *t) {
    buf *b = &t->pes;
    if (b->n >= 9 && b->p[0] == 0 && b->p[1] == 0 && b->p[2] == 1) {
        size_t start = 9 + (size_t)b->p[8], stop = b->n;
        size_t told = (size_t)(b->p[4] << 8 | b->p[5]);
        if (told && 6 + told < stop) stop = 6 + told;
        int flags = b->p[7] >> 6;
        int hasTime = flags >= 2 && b->p[8] >= 5 && b->n >= 14;
        int64_t pts = hasTime ? stamp(b->p + 9) : 0, dts = pts;
        if (flags == 3 && b->p[8] >= 10 && b->n >= 19) dts = stamp(b->p + 14);
        if (start < stop) {
            if (t->codec <= HEVC) videoData(m, t, b->p + start, stop - start, hasTime, pts, dts);
            else audioData(m, t, b->p + start, stop - start, hasTime, pts);
        }
    }
    b->n = 0;
}

static track *trackFor(mux *m, input *in, int codec, int order) {
    for (int i = 0; i < m->nt; i++) {
        track *t = &m->t[i];
        if (t->file != in->index || (t->codec <= HEVC) != (codec <= HEVC)) continue;
        if (order-- == 0) {
            if (t->codec != codec) { m->err = TS2MP4_UNSUPPORTED; return NULL; }
            return t;
        }
    }
    if (m->nt == MAX_TRACKS) { m->err = TS2MP4_UNSUPPORTED; return NULL; }
    track *t = &m->t[m->nt++];
    t->codec = codec; t->file = in->index; t->pid = -1;
    if (codec <= HEVC) t->scale = 90000;
    return t;
}

static void readPmt(mux *m, input *in, const uint8_t *s, size_t n) {
    if (n < 16 || s[0] != 2) return;
    size_t i = 12 + ((size_t)(s[10] & 15) << 8 | s[11]), stop = n - 4;
    int8_t map[8192];
    memset(map, -1, sizeof map);
    int videos = 0, sounds = 0;
    while (i + 5 <= stop) {
        int type = s[i], pid = (s[i + 1] & 31) << 8 | s[i + 2], codec = 0;
        size_t info = (size_t)(s[i + 3] & 15) << 8 | s[i + 4], d = i + 5;
        i = d + info;
        if (i > stop) break;
        switch (type) {
        case 0x1b: codec = H264; break;
        case 0x24: codec = HEVC; break;
        case 0x0f: codec = AAC; break;
        case 0x03: case 0x04: codec = MP3; break;
        case 0x06: // dữ liệu riêng: có thể là tiếng AC-3, Opus
            for (; d + 2 <= i; d += 2 + (size_t)s[d + 1]) {
                int tag = s[d];
                if (tag == 0x6a || tag == 0x7a || tag == 0x7b || tag == 0x7c) codec = -1;
                if (tag == 5 && d + 6 <= i && (!memcmp(s + d + 2, "Opus", 4) || !memcmp(s + d + 2, "AC-3", 4) || !memcmp(s + d + 2, "EAC3", 4))) codec = -1;
            }
            break;
        case 0x05: case 0x0b: case 0x0c: case 0x0d: case 0x15: case 0x86: break; // dữ liệu kèm, không phải hình tiếng
        default: codec = -1;
        }
        if (codec < 0) { m->err = TS2MP4_UNSUPPORTED; return; }
        if (!codec) continue;
        if (codec <= HEVC && (videos || in->index)) { // hai luồng hình: chưa làm; file tiếng riêng thì bỏ hình
            if (!in->index) { m->err = TS2MP4_UNSUPPORTED; return; }
            continue;
        }
        track *t = trackFor(m, in, codec, codec <= HEVC ? videos++ : sounds++);
        if (!t) return;
        if (t->pid != pid) { finishPes(m, t); t->pid = pid; }
        map[pid] = (int8_t)(t - m->t);
    }
    memcpy(in->map, map, sizeof map);
    in->known = 1;
}

/// Gom một bảng PAT hoặc PMT; `which` 0 là PAT.
static void table(mux *m, input *in, int which, const uint8_t *d, size_t n, int fresh) {
    buf *b = &in->section[which];
    if (fresh) {
        if (!n || (size_t)d[0] + 1 > n) return;
        size_t skip = (size_t)d[0] + 1;
        d += skip; n -= skip; b->n = 0;
    } else if (!b->n) return;
    if (b->n + n > 8192) { b->n = 0; return; }
    put(m, b, d, n);
    if (b->n < 3 || m->err) return;
    size_t need = 3 + ((size_t)(b->p[1] & 15) << 8 | b->p[2]);
    if (b->n < need) return;
    if (which) readPmt(m, in, b->p, need);
    else if (b->p[0] == 0 && need >= 16) {
        for (size_t i = 8; i + 8 <= need; i += 4)
            if (b->p[i] || b->p[i + 1]) { in->pmt = (b->p[i + 2] & 31) << 8 | b->p[i + 3]; break; }
    }
    b->n = 0;
}

static void packet(mux *m, input *in, const uint8_t *p) {
    int pid = (p[1] & 31) << 8 | p[2], fresh = p[1] & 0x40, control = (p[3] >> 4) & 3;
    if (p[1] & 0x80 || !(control & 1) || pid == 8191) return;
    int which = pid == 0 ? 0 : pid == in->pmt ? 1 : -1;
    int index = in->map[pid];
    if (which < 0 && index < 0) return;
    if (p[3] & 0xc0) { m->err = TS2MP4_UNSUPPORTED; return; } // bị khoá
    // Gói lặp y hệt gói trước là gói gửi dư.
    if (!in->lastPkt[pid]) {
        in->lastPkt[pid] = calloc(1, PKT);
        if (!in->lastPkt[pid]) { m->err = TS2MP4_MEMORY; return; }
    } else if (which < 0 && !memcmp(in->lastPkt[pid], p, PKT)) return;
    memcpy(in->lastPkt[pid], p, PKT);
    size_t at = 4;
    if (control & 2) at += 1 + (size_t)p[4];
    if (at >= PKT) return;
    if (which >= 0) { table(m, in, which, p + at, PKT - at, fresh); return; }
    track *t = &m->t[index];
    if (fresh) finishPes(m, t);
    else if (!t->pes.n) return;
    if (t->pes.n > MAX_UNIT) { m->err = TS2MP4_UNSUPPORTED; return; }
    put(m, &t->pes, p + at, PKT - at);
}

/// Đọc và xử lý một mẻ.
static void readSome(mux *m, input *in) {
    if (in->pos) { memmove(in->b, in->b + in->pos, in->n - in->pos); in->n -= in->pos; in->pos = 0; }
    size_t got = fread(in->b + in->n, 1, sizeof in->b - in->n, in->f);
    if (!got) {
        if (ferror(in->f)) { m->err = TS2MP4_IO; return; }
        in->eof = 1;
    }
    in->n += got; in->at += (int64_t)got;
    while (!m->err && in->pos + PKT <= in->n) {
        const uint8_t *p = in->b + in->pos;
        size_t left = in->n - in->pos;
        int good = p[0] == 0x47 && (left <= PKT || p[PKT] == 0x47);
        // Gói cuối của một mẩu có thể đứng trước rác: vẫn nhận nếu gói trước đó liền mạch.
        if (!good && p[0] == 0x47 && in->pos >= PKT && in->b[in->pos - PKT] == 0x47) good = 1;
        if (good) { packet(m, in, p); in->pos += PKT; } else {
            if (left < PKT * 3 && !in->eof) break;
            in->pos++;
        }
    }
    if (in->eof) for (int i = 0; i < m->nt && !m->err; i++) {
        track *t = &m->t[i];
        if (t->file != in->index) continue;
        finishPes(m, t);
        if (t->codec <= HEVC) finishUnit(m, t);
    }
}

static int64_t reached(const mux *m, const input *in) {
    int64_t v = INT64_MIN;
    for (int i = 0; i < m->nt; i++) if (m->t[i].file == in->index && m->t[i].ns && m->t[i].expected > v) v = m->t[i].expected;
    return v;
}

// ---- phần mục lục của MP4

static void matrix(mux *m, buf *b) {
    static const uint32_t v[9] = {0x10000, 0, 0, 0, 0x10000, 0, 0, 0, 0x40000000};
    for (int i = 0; i < 9; i++) p32(m, b, v[i]);
}

static void writeTrack(mux *m, buf *b, track *t, int id, int64_t base, int alternate, uint64_t *longest) {
    int video = t->codec <= HEVC;
    uint64_t media = 0;
    for (size_t i = 0; i < t->ns; i++) media += t->s[i].dur;
    uint64_t lead = (uint64_t)(t->firstPts > t->start ? t->firstPts - t->start : 0);
    if (!video || lead > media) lead = 0;
    uint64_t wait = (uint64_t)(t->firstPts > base ? t->firstPts - base : 0) / 90;
    uint64_t shown = media * 1000 / t->scale; // phần dẫn đầu là bù cho cts, không làm phim ngắn đi
    if (wait + shown > *longest) *longest = wait + shown;

    size_t trak = box(m, b, "trak");
    size_t x = fullbox(m, b, "tkhd", 0x1000000 | (alternate ? 6 : 7));
    p64(m, b, 0); p64(m, b, 0); p32(m, b, (uint32_t)id); p32(m, b, 0); p64(m, b, wait + shown);
    zeros(m, b, 8); p16(m, b, 0); p16(m, b, video ? 0 : 1); p16(m, b, video ? 0 : 0x100); p16(m, b, 0);
    matrix(m, b); p32(m, b, video ? t->width << 16 : 0); p32(m, b, video ? t->height << 16 : 0);
    end(m, b, x);

    size_t edts = box(m, b, "edts");
    x = fullbox(m, b, "elst", 0x1000000);
    p32(m, b, wait ? 2 : 1);
    if (wait) { p64(m, b, wait); p64(m, b, UINT64_MAX); p32(m, b, 0x10000); }
    p64(m, b, shown); p64(m, b, lead); p32(m, b, 0x10000);
    end(m, b, x); end(m, b, edts);

    size_t mdia = box(m, b, "mdia");
    x = fullbox(m, b, "mdhd", 0x1000000);
    p64(m, b, 0); p64(m, b, 0); p32(m, b, t->scale); p64(m, b, media); p16(m, b, 0x55c4); p16(m, b, 0);
    end(m, b, x);
    x = fullbox(m, b, "hdlr", 0);
    p32(m, b, 0); put(m, b, video ? "vide" : "soun", 4); zeros(m, b, 12); put(m, b, video ? "Video" : "Audio", 6);
    end(m, b, x);
    size_t minf = box(m, b, "minf");
    if (video) { x = fullbox(m, b, "vmhd", 1); zeros(m, b, 8); } else { x = fullbox(m, b, "smhd", 0); zeros(m, b, 4); }
    end(m, b, x);
    size_t dinf = box(m, b, "dinf"), dref = fullbox(m, b, "dref", 0);
    p32(m, b, 1); x = fullbox(m, b, "url ", 1); end(m, b, x); end(m, b, dref); end(m, b, dinf);

    size_t stbl = box(m, b, "stbl");
    x = fullbox(m, b, "stsd", 0); p32(m, b, t->nentries);
    for (uint32_t i = 0; i < t->nentries; i++) put(m, b, t->entries[i].p, t->entries[i].n);
    end(m, b, x);

    // Bảng gộp các mẫu liền nhau giống nhau.
    for (int pass = 0; pass < (video ? 2 : 1); pass++) {
        x = fullbox(m, b, pass ? "ctts" : "stts", 0);
        size_t at = b->n; uint32_t runs = 0;
        p32(m, b, 0);
        for (size_t i = 0; i < t->ns;) {
            uint32_t v = pass ? (uint32_t)t->s[i].cts : t->s[i].dur;
            size_t j = i;
            while (j < t->ns && (pass ? (uint32_t)t->s[j].cts : t->s[j].dur) == v) j++;
            p32(m, b, (uint32_t)(j - i)); p32(m, b, v); runs++; i = j;
        }
        if (!m->err) for (int k = 0; k < 4; k++) b->p[at + (size_t)k] = (uint8_t)(runs >> (24 - 8 * k));
        end(m, b, x);
    }
    if (video) {
        uint32_t keys = 0;
        for (size_t i = 0; i < t->ns; i++) keys += t->s[i].key;
        x = fullbox(m, b, "stss", 0); p32(m, b, keys);
        for (size_t i = 0; i < t->ns; i++) if (t->s[i].key) p32(m, b, (uint32_t)i + 1);
        end(m, b, x);
    }
    x = fullbox(m, b, "stsc", 0);
    size_t at = b->n; uint32_t runs = 0;
    p32(m, b, 0);
    for (size_t i = 0; i < t->nc; i++) {
        if (i && t->c[i].count == t->c[i - 1].count && t->c[i].entry == t->c[i - 1].entry) continue;
        p32(m, b, (uint32_t)i + 1); p32(m, b, t->c[i].count); p32(m, b, t->c[i].entry + 1); runs++;
    }
    if (!m->err) for (int k = 0; k < 4; k++) b->p[at + (size_t)k] = (uint8_t)(runs >> (24 - 8 * k));
    end(m, b, x);
    x = fullbox(m, b, "stsz", 0); p32(m, b, 0); p32(m, b, (uint32_t)t->ns);
    for (size_t i = 0; i < t->ns; i++) p32(m, b, t->s[i].size);
    end(m, b, x);
    x = fullbox(m, b, "co64", 0); p32(m, b, (uint32_t)t->nc);
    for (size_t i = 0; i < t->nc; i++) p64(m, b, t->c[i].at);
    end(m, b, x);
    end(m, b, stbl); end(m, b, minf); end(m, b, mdia); end(m, b, trak);
}

static void writeIndex(mux *m, uint64_t mdat) {
    int64_t base = INT64_MAX;
    int videos = 0;
    for (int i = 0; i < m->nt; i++) if (m->t[i].ns) {
        if (m->t[i].firstPts < base) base = m->t[i].firstPts;
        videos += m->t[i].codec <= HEVC;
    }
    if (base == INT64_MAX) { m->err = TS2MP4_UNSUPPORTED; return; }
    uint64_t stop = m->pos, longest = 0;
    buf tracks = {0}, b = {0};
    int id = 1, sounds = 0;
    for (int i = 0; i < m->nt; i++) if (m->t[i].ns) {
        int audio = m->t[i].codec > HEVC;
        writeTrack(m, &tracks, &m->t[i], id++, base, audio && sounds, &longest);
        sounds += audio;
    }
    size_t moov = box(m, &b, "moov"), x = fullbox(m, &b, "mvhd", 0x1000000);
    p64(m, &b, 0); p64(m, &b, 0); p32(m, &b, 1000); p64(m, &b, longest); p32(m, &b, 0x10000); p16(m, &b, 0x100); zeros(m, &b, 10);
    matrix(m, &b); zeros(m, &b, 24); p32(m, &b, (uint32_t)id);
    end(m, &b, x);
    put(m, &b, tracks.p, tracks.n);
    end(m, &b, moov);
    emit(m, b.p, b.n);
    free(b.p); free(tracks.p);
    buf head = {0};
    p64(m, &head, stop - mdat);
    if (!m->err && (fseeko(m->out, (off_t)mdat + 8, SEEK_SET) || fwrite(head.p, 1, 8, m->out) != 8)) m->err = TS2MP4_IO;
    free(head.p);
}

int ts2mp4(const char *video, const char *audio, const char *out, int (*step)(void *, double), void *context) {
    mux *m = calloc(1, sizeof *m);
    if (!m) return TS2MP4_MEMORY;
    int64_t total = 0;
    m->nin = audio ? 2 : 1;
    for (int i = 0; i < m->nin; i++) {
        input *in = &m->in[i];
        in->index = i; in->pmt = -1;
        memset(in->map, -1, sizeof in->map);
        in->f = fopen(i ? audio : video, "rb");
        if (!in->f || fseeko(in->f, 0, SEEK_END)) { m->err = TS2MP4_IO; break; }
        in->size = ftello(in->f);
        total += in->size;
        rewind(in->f);
    }
    if (!m->err && !(m->out = fopen(out, "wb"))) m->err = TS2MP4_IO;
    uint64_t mdat = 0;
    if (!m->err) {
        buf b = {0};
        size_t x = box(m, &b, "ftyp");
        put(m, &b, "isom", 4); p32(m, &b, 512); put(m, &b, "isomiso2avc1mp41", 16);
        end(m, &b, x);
        mdat = b.n;
        p32(m, &b, 1); put(m, &b, "mdat", 4); p64(m, &b, 0);
        emit(m, b.p, b.n);
        free(b.p);
    }
    for (int turn = 0; !m->err; turn++) {
        input *in = NULL;
        // Hai file thì đọc file đang chậm hơn, để hình và tiếng nằm gần nhau.
        for (int i = 0; i < m->nin; i++) {
            input *c = &m->in[i];
            if (!c->eof && (!in || reached(m, c) < reached(m, in))) in = c;
        }
        if (!in) break;
        readSome(m, in);
        if (!in->known && in->at > (8 << 20)) m->err = TS2MP4_UNSUPPORTED;
        if (step && turn % 32 == 0) {
            int64_t done = 0;
            for (int i = 0; i < m->nin; i++) done += m->in[i].at;
            if (step(context, total ? (double)done / (double)total : 0)) m->err = m->err ? m->err : TS2MP4_CANCELLED;
        }
    }
    // Có file tiếng riêng mà không đọc ra tiếng: báo để giữ cách cũ, đừng làm mất tiếng.
    for (int i = 0; i < m->nin && !m->err; i++) if (reached(m, &m->in[i]) == INT64_MIN) m->err = TS2MP4_UNSUPPORTED;
    for (int i = 0; i < m->nt; i++) flushChunk(m, &m->t[i]);
    if (!m->err) writeIndex(m, mdat);
    if (m->out && fclose(m->out) && !m->err) m->err = TS2MP4_IO;

    int err = m->err;
    for (int i = 0; i < m->nin; i++) {
        input *in = &m->in[i];
        if (in->f) fclose(in->f);
        for (int k = 0; k < 8192; k++) free(in->lastPkt[k]);
        free(in->section[0].p); free(in->section[1].p);
    }
    for (int i = 0; i < m->nt; i++) {
        track *t = &m->t[i];
        free(t->s); free(t->c); free(t->pending.p); free(t->pes.p); free(t->unit.p); free(t->es.p);
        for (uint32_t k = 0; k < t->nentries; k++) free(t->entries[k].p);
        for (int k = 0; k < 16; k++) free(t->vps[k].p);
        for (int k = 0; k < 32; k++) free(t->sps[k].p);
        for (int k = 0; k < 256; k++) free(t->pps[k].p);
    }
    free(m);
    if (err && out) remove(out);
    return err;
}
