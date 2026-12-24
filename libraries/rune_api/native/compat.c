/* Rune and its dependencies call libc entry points newer than the glibc neojac
 * links against: gettid (2.30) always, and memfd_create (2.27) in `neojac cargo`
 * builds, which target glibc 2.17. Invoke the Linux syscalls directly while
 * preserving their errno results.
 * This library is linked once by the native adapter, not copied per widget.
 */
#define _GNU_SOURCE
#include <sys/syscall.h>
#include <unistd.h>

int memfd_create(const char *name, unsigned int flags) {
    return (int)syscall(SYS_memfd_create, name, (long)flags);
}

pid_t gettid(void) {
    return (pid_t)syscall(SYS_gettid);
}
