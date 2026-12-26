#include "crashlog.h"
#include <execinfo.h>
#include <fcntl.h>
#include <signal.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

// Lúc app đang văng chỉ được dùng những thứ đã chuẩn bị sẵn: không xin bộ nhớ, không gọi Swift.
static int out = -1;
static char first[256];
static void *frames[96];

static void put(const char *s) { (void)write(out, s, strlen(s)); }

static void put_number(long n) {
    char text[24];
    int i = sizeof text - 1;
    text[i] = 0;
    if (n == 0) text[--i] = '0';
    while (n > 0 && i > 0) { text[--i] = '0' + n % 10; n /= 10; }
    put(text + i);
}

static const char *name(int s) {
    switch (s) {
        case SIGABRT: return "SIGABRT";
        case SIGILL: return "SIGILL";
        case SIGTRAP: return "SIGTRAP";
        case SIGSEGV: return "SIGSEGV";
        case SIGBUS: return "SIGBUS";
        default: return "SIGFPE";
    }
}

static void caught(int s) {
    signal(s, SIG_DFL);
    if (out >= 0) {
        put("\n=== ");
        put_number((long)time(NULL));
        put("\n");
        put(first);
        put("\n");
        put(name(s));
        put("\n");
        backtrace_symbols_fd(frames, backtrace(frames, sizeof frames / sizeof frames[0]), out);
        fsync(out);
    }
    raise(s);
}

void crashlog_start(const char *path, const char *head) {
    strlcpy(first, head, sizeof first);
    out = open(path, O_WRONLY | O_CREAT | O_APPEND, 0600);
    // Gọi thử một lần để hệ thống nạp sẵn phần cần dùng.
    backtrace(frames, 1);
    int all[] = {SIGABRT, SIGILL, SIGTRAP, SIGSEGV, SIGBUS, SIGFPE};
    for (int i = 0; i < 6; i++) signal(all[i], caught);
}
