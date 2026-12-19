#ifndef RUNE_PROOF_HEADLESS_H
#define RUNE_PROOF_HEADLESS_H

#include <stdint.h>

// Single-threaded, single-window fixture. The control occupies slot 2.
void hl_submit(int64_t revision, int64_t rows,
               int64_t (*press)(int64_t revision, int64_t slot),
               int64_t (*installed)(int64_t revision),
               void (*discarded)(int64_t revision));
int64_t hl_pump(void);
int64_t hl_press(int64_t slot);
void hl_close(void);

#endif
