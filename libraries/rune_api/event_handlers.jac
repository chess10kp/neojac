"""Root-scoped, typed handlers for the staged Rune host."""

import from native_runtime.native_ui { NativeRoot, dispatch }

obj EventHandlers {
    has ui: NativeRoot,
        token: int,
        scope: EventScope,
        errors: list[str];

    def checked(run: Callable[[], int]) -> int;

    def on_key(tree: El, handler: Callable[[KeySnapshot], int]) -> El;

    def on_any_press(tree: El, handler: Callable[[PointerSnapshot], int]) -> El;

    def on_move(tree: El, handler: Callable[[PointerSnapshot], int]) -> El;

    def on_paste(tree: El, handler: Callable[[PasteSnapshot], int]) -> El;

    def on_wheel(tree: El, handler: Callable[[WheelSnapshot], int]) -> El;

    def on_magnify(tree: El, handler: Callable[[MagnifySnapshot], int]) -> El;

    def on_rotate(tree: El, handler: Callable[[RotateSnapshot], int]) -> El;

    def on_drop_files(tree: El, handler: Callable[[FileDropSnapshot], int]) -> El;

    def on_focus(tree: El, handler: Callable[[bool], int]) -> El;
}
