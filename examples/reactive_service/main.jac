"""Run a task service with two clients of its remaining-task count."""

import sys;
import from stdjac { batch }

def demo;

with entry:__main__ {
    if "--bench" in sys.argv {
        benchmark();
    } else {
        demo();
    }
}
