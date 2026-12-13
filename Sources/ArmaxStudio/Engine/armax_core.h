#ifndef ARMAX_CORE_H
#define ARMAX_CORE_H

#include <stddef.h>
#include <stdint.h>

typedef struct {
    uint8_t *ptr;
    size_t len;
    size_t cap;
} ArmaxBuffer;

char *armax_core_version(void);
char *armax_import_place(const uint8_t *data, size_t len, const char *fallback_name);
char *armax_run_luau(const char *project_json);
ArmaxBuffer armax_export_rbxl(const char *project_json);
void armax_free_string(char *ptr);
void armax_free_buffer(ArmaxBuffer buf);

#endif
