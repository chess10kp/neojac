"""A clickable counter built from a component factory, closed by the window."""

import sys;
import asyncio;
import from rune_api { Col, Element, Text, Pressable }
import from rune_api.native { El, tok_accent }
import from rune_api.native_ui {
    NativeRoot,
    component,
    state_cell,
    write_cell,
    effect,
    subtree_key,
    dispatch,
}
import from rune_api.desktop_driver { run_component, run_async_component }
import from rune_api.native_asyncio { UiLoop }
import from rune_api.native_async_effects { AsyncCell, async_effect }

glob values: list[int] = [],
     stopped = False,
     history: list[str] = [],
     errors: list[str] = [],
     testing = len(sys.argv) > 1 and sys.argv[1] == "--window";

def counter(ui: NativeRoot, token: int) -> El;

async def advance(handle: AsyncCell[int]);
def timer_view(ui: NativeRoot, token: int, host: UiLoop) -> El;

with entry {
    if len(sys.argv) > 1 and sys.argv[1] == "--async-demo" {
        run_async_component(timer_view, lambda -> bool { return len(values) >= 3; });
        if not stopped or values != [0, 1, 2] {
            raise RuntimeError("timer or cancellation missed");
        }
        print(values);
        print("cancelled");
    } else {
        run_component(
            counter, lambda -> bool { return len(errors) > 0 or (testing and len(history) >= 9); }
        );
        if len(errors) > 0 {
            raise RuntimeError(errors[0]);
        }
        if testing {
            print(history);
        }
    }
}
