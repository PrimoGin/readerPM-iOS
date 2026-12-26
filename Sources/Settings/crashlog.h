#ifndef crashlog_h
#define crashlog_h
/// Mở sẵn file và bắt các tín hiệu làm app văng; `head` là dòng ghi bản app, bản iOS.
void crashlog_start(const char *path, const char *head);
#endif
