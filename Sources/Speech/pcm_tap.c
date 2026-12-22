#include "pcm_tap.h"
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>

#define RATE 16000
#define MARKS 4096

typedef struct { int64_t sample; int64_t ms; } Mark;

struct PCMTap {
    pthread_mutex_t lock;
    pthread_cond_t moved;
    int16_t *ring;
    int64_t size, in, out; // số mẫu từ đầu; chỗ trong vòng là phần dư
    Mark marks[MARKS];     // mốc giờ của từng gói VLC đưa
    int64_t mark_in, mark_out;
    int64_t first_pts;
    int has_first, closed;
    uint8_t *spare;
    size_t spare_size;
};

PCMTap *pcm_tap_new(int seconds) {
    PCMTap *t = calloc(1, sizeof *t);
    if (!t) return NULL;
    t->size = (int64_t)seconds * RATE;
    t->ring = malloc((size_t)t->size * sizeof(int16_t));
    if (!t->ring) { free(t); return NULL; }
    pthread_mutex_init(&t->lock, NULL);
    pthread_cond_init(&t->moved, NULL);
    return t;
}

static void prerender(void *data, uint8_t **buffer, size_t size) {
    PCMTap *t = data;
    if (size > t->spare_size) {
        free(t->spare);
        t->spare = malloc(size);
        t->spare_size = t->spare ? size : 0;
    }
    *buffer = t->spare;
}

static void postrender(void *data, uint8_t *pcm, unsigned channels, unsigned rate, unsigned samples, unsigned bits, size_t bytes, int64_t pts) {
    PCMTap *t = data;
    (void)rate; (void)bits;
    if (!pcm || channels == 0) return;
    int64_t n = samples;
    if ((size_t)n * channels * 2 > bytes) n = (int64_t)(bytes / channels / 2);
    const int16_t *from = (const int16_t *)pcm;
    pthread_mutex_lock(&t->lock);
    if (!t->has_first) { t->has_first = 1; t->first_pts = pts; }
    while (!t->closed && t->mark_in - t->mark_out >= MARKS) pthread_cond_wait(&t->moved, &t->lock);
    if (!t->closed) {
        t->marks[t->mark_in++ % MARKS] = (Mark){ t->in, (pts - t->first_pts) / 1000 };
        pthread_cond_broadcast(&t->moved);
    }
    for (int64_t i = 0; i < n && !t->closed;) {
        while (!t->closed && t->in - t->out >= t->size) pthread_cond_wait(&t->moved, &t->lock);
        if (t->closed) break;
        int64_t room = t->size - (t->in - t->out);
        for (; i < n && room > 0; i++, room--) t->ring[t->in++ % t->size] = from[i * channels];
        pthread_cond_broadcast(&t->moved);
    }
    pthread_mutex_unlock(&t->lock);
}

void pcm_tap_option(PCMTap *t, char *out, size_t size) {
    snprintf(out, size,
             // Hình được chọn nhưng đổ đi: tắt hẳn hình thì VLC nhảy sai chỗ với MKV, để lỗi thì đôi khi mất cả tiếng.
             ":sout=#duplicate{dst=\"transcode{acodec=s16l,channels=1,samplerate=16000}:smem{no-time-sync,"
             "audio-prerender-callback=%lld,audio-postrender-callback=%lld,audio-data=%lld}\",select=audio,dst=dummy,select=noaudio}",
             (long long)(intptr_t)prerender, (long long)(intptr_t)postrender, (long long)(intptr_t)t);
}

int pcm_tap_read(PCMTap *t, int16_t *out, int max, int wait_ms, int64_t *at) {
    struct timeval now;
    gettimeofday(&now, NULL);
    int64_t us = (int64_t)now.tv_usec + (int64_t)wait_ms * 1000;
    struct timespec until = { now.tv_sec + us / 1000000, (us % 1000000) * 1000 };
    pthread_mutex_lock(&t->lock);
    while (!t->closed && t->in == t->out)
        if (pthread_cond_timedwait(&t->moved, &t->lock, &until)) break;
    int64_t have = t->closed ? 0 : t->in - t->out;
    if (have > max) have = max;
    if (have > 0) {
        while (t->mark_out + 1 < t->mark_in && t->marks[(t->mark_out + 1) % MARKS].sample <= t->out) t->mark_out++;
        Mark m = t->marks[t->mark_out % MARKS];
        *at = m.ms + (t->out - m.sample) * 1000 / RATE;
        // Không đọc vắt qua chỗ tiếng bị hở, để mốc giờ của cả khúc đều đúng.
        for (int64_t k = t->mark_out + 1; k < t->mark_in; k++) {
            Mark next = t->marks[k % MARKS];
            if (next.sample >= t->out + have) break;
            int64_t meant = m.ms + (next.sample - m.sample) * 1000 / RATE;
            if (next.sample > t->out && llabs(next.ms - meant) > 60) { have = next.sample - t->out; break; }
        }
        for (int64_t i = 0; i < have; i++) out[i] = t->ring[(t->out + i) % t->size];
        t->out += have;
        pthread_cond_broadcast(&t->moved);
    }
    pthread_mutex_unlock(&t->lock);
    return (int)have;
}

void pcm_tap_close(PCMTap *t) {
    pthread_mutex_lock(&t->lock);
    t->closed = 1;
    pthread_cond_broadcast(&t->moved);
    pthread_mutex_unlock(&t->lock);
}

void pcm_tap_free(PCMTap *t) {
    if (!t) return;
    pthread_cond_destroy(&t->moved);
    pthread_mutex_destroy(&t->lock);
    free(t->ring);
    free(t->spare);
    free(t);
}
