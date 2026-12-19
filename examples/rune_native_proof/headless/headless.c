#include "headless.h"

struct frame {
    int64_t revision, rows;
    int64_t (*press)(int64_t, int64_t);
    int64_t (*installed)(int64_t);
    void (*discarded)(int64_t);
};

static struct frame queued, active;

static void discard_queued(void) {
    struct frame old = queued;
    queued = (struct frame){0};
    if (old.discarded) old.discarded(old.revision);
}

void hl_submit(int64_t revision, int64_t rows,
               int64_t (*press)(int64_t, int64_t),
               int64_t (*installed)(int64_t), void (*discarded)(int64_t)) {
    discard_queued();
    queued = (struct frame){revision, rows, press, installed, discarded};
}

int64_t hl_pump(void) {
    if (!queued.press) return -1;
    active = queued;
    queued = (struct frame){0};
    return active.installed(active.revision);
}

int64_t hl_press(int64_t slot) {
    if (!active.press || slot < 0 || (slot >= active.rows && slot != 2)) return -1;
    return active.press(active.revision, slot);
}

void hl_close(void) {
    discard_queued();
    active = (struct frame){0};
}
