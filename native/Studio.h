#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
uint64_t studio_send(const char *json);
int studio_read(uint64_t id, char *buffer, int capacity);
void studio_cancel(uint64_t id);
int madar_qwen(const char *path, const char *command);
#ifdef __cplusplus
}
#endif
