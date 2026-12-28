#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
uint64_t studio_send(const char *json);
int studio_read(uint64_t id, char *buffer, int capacity);
void studio_cancel(uint64_t id);
#ifdef __cplusplus
}
#endif
