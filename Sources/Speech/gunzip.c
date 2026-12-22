#include "gunzip.h"
#include <stdio.h>
#include <stdlib.h>
#include <zlib.h>

int rpm_gunzip(const char *from, const char *to) {
    const unsigned step = 1 << 20;
    int bad = 1;
    unsigned char *buffer = malloc(step);
    gzFile in = buffer ? gzopen(from, "rb") : NULL;
    FILE *out = in ? fopen(to, "wb") : NULL;
    if (out) {
        int n;
        bad = 0;
        while ((n = gzread(in, buffer, step)) > 0)
            if (fwrite(buffer, 1, (size_t)n, out) != (size_t)n) { bad = 2; break; }
        if (n < 0) bad = 3;
        if (fclose(out) != 0) bad = 2;
    }
    // File bị cắt cụt thì gzclose báo lỗi.
    if (in && gzclose_r(in) != Z_OK) bad = 3;
    free(buffer);
    return bad;
}
