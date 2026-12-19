"""Build Rune elements from the markup a native JSX element writes."""

import from stdjac.native_ui { NativeRoot, dispatch }

def plain(tree: Node) -> str;
def number(tree: Node, name: str, fallback: f32) -> f32;
def press(
    ui: NativeRoot, token: int, act: Callable[[], int], errors: list[str]
) -> Callable[[], int];
def build(
    ui: NativeRoot, token: int, tree: Node, table: dict[str, Callable[[], int]], errors: list[str]
) -> El;
def render_markup(
    ui: NativeRoot, token: int, src: str, table: dict[str, Callable[[], int]], errors: list[str]
) -> El;
