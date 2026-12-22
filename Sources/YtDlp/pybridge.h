#ifndef PYBRIDGE_H
#define PYBRIDGE_H

/// Bật Python nằm trong app. Trả về NULL nếu được, không thì chữ báo lỗi (gọi `pybridge_free`).
char *pybridge_start(const char *home, const char *executable, const char *cache, const char *const *paths, int count);

/// Gọi `module.function(argument)`, cả hai đầu là chữ. `failed` khác 0 thì chữ trả về là lỗi. Gọi từ luồng nào cũng được.
char *pybridge_call(const char *module, const char *function, const char *argument, int *failed);

void pybridge_free(char *text);

#endif
