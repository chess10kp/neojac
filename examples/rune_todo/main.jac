"""A keyed todo list written in JSX and driven by real window input."""

import sys;
import from rune_api.native { El }
import from rune_api.native_ui {
    NativeRoot,
    Frame,
    component,
    state_cell,
    write_cell,
    effect,
    subtree_key,
}
import from rune_api.desktop_driver { run_component }
import from rune_api.markup { render_markup }
import from rune_api.markup { render_markup }

glob history: list[str] = [],
     errors: list[str] = [],
     testing = len(sys.argv) > 1 and sys.argv[1] == "--window";

def item(ui: NativeRoot, top: Frame, name: str, table: dict[str, Callable[[], int]]) -> Markup;
def todo(ui: NativeRoot, token: int) -> El;

with entry {
    run_component(
        todo, lambda -> bool { return len(errors) > 0 or (testing and len(history) >= 6); }
    );
    if len(errors) > 0 {
        raise RuntimeError(errors[0]);
    }
    if testing {
        print(history);
    }
}
