// Linux glibc profiling helper for the paired benchmark subprocess only.
#include <errno.h>
#include <stdint.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

#ifndef __GLIBC__
#error "The allocation benchmark requires glibc."
#endif
extern void *__libc_malloc(size_t);
extern void *__libc_calloc(size_t, size_t);
extern void *__libc_realloc(void *, size_t);
extern void *__libc_memalign(size_t, size_t);

static _Atomic uint64_t calls[4];
static _Atomic uint64_t bytes;

static void *record(void *value, int kind, size_t size) {
    if (value) {
        atomic_fetch_add_explicit(&calls[kind], 1, memory_order_relaxed);
        atomic_fetch_add_explicit(&bytes, size, memory_order_relaxed);
    }
    return value;
}
void *malloc(size_t size) {
    return record(__libc_malloc(size), 0, size);
}
void *calloc(size_t count, size_t size) {
    return record(__libc_calloc(count, size), 1, count * size);
}
void *realloc(void *old, size_t size) {
    return record(__libc_realloc(old, size), 2, size);
}
int posix_memalign(void **out, size_t align, size_t size) {
    if (align < sizeof(void *) || (align & (align - 1))) return EINVAL;
    int saved = errno;
    void *p = __libc_memalign(align, size);
    errno = saved;
    if (!p) return ENOMEM;
    *out = record(p, 3, size);
    return 0;
}
__attribute__((destructor)) static void report_counts(void) {
    char line[160];
    int n = snprintf(line, sizeof(line), "allocations %lu %lu %lu %lu %lu\n",
                     (unsigned long)calls[0], (unsigned long)calls[1],
                     (unsigned long)calls[2], (unsigned long)calls[3],
                     (unsigned long)bytes);
    if (n > 0 && (size_t)n < sizeof(line)) (void)write(2, line, (size_t)n);
}
