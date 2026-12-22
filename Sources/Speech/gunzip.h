#ifndef GUNZIP_H
#define GUNZIP_H

/// Giải nén .gz ra file mới. 0 là xong; số khác là hỏng hoặc hết chỗ.
int rpm_gunzip(const char *from, const char *to);

#endif
