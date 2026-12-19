"""Root-scoped, typed handlers for the staged Rune host."""

import from desktop {
    EventScope,
    KeySnapshot,
    PasteSnapshot,
    PointerSnapshot,
    WheelSnapshot,
    MagnifySnapshot,
    RotateSnapshot,
    FileDropSnapshot,
    El,
}
import from native_ui { NativeRoot, dispatch }

obj EventHandlers {
    has ui: NativeRoot,
        token: int,
        scope: EventScope,
        errors: list[str];

    def checked(run: Callable[[], int]) -> int {
        try {
            return dispatch(self.ui, self.token, run);
        } except Exception as error {
            self.errors.append(str(error));
            return -10;
        }
    }

    def on_key(tree: El, handler: Callable[[KeySnapshot], int]) -> El {
        receive = lambda -> int { return handler(self.scope.take_key()); };
        return self.scope.on_key(tree, lambda -> int { return self.checked(receive); });
    }

    def on_any_press(tree: El, handler: Callable[[PointerSnapshot], int]) -> El {
        receive = lambda -> int { return handler(self.scope.take_pointer()); };
        return self.scope.on_any_press(tree, lambda -> int { return self.checked(receive); });
    }

    def on_move(tree: El, handler: Callable[[PointerSnapshot], int]) -> El {
        receive = lambda -> int { return handler(self.scope.take_pointer()); };
        return self.scope.on_move(tree, lambda -> int { return self.checked(receive); });
    }

    def on_paste(tree: El, handler: Callable[[PasteSnapshot], int]) -> El {
        receive = lambda -> int { return handler(self.scope.take_paste()); };
        return self.scope.on_paste(tree, lambda -> int { return self.checked(receive); });
    }

    def on_wheel(tree: El, handler: Callable[[WheelSnapshot], int]) -> El {
        receive = lambda -> int { return handler(self.scope.take_wheel()); };
        return self.scope.on_wheel(tree, lambda -> int { return self.checked(receive); });
    }

    def on_magnify(tree: El, handler: Callable[[MagnifySnapshot], int]) -> El {
        receive = lambda -> int { return handler(self.scope.take_magnify()); };
        return self.scope.on_magnify(tree, lambda -> int { return self.checked(receive); });
    }

    def on_rotate(tree: El, handler: Callable[[RotateSnapshot], int]) -> El {
        receive = lambda -> int { return handler(self.scope.take_rotate()); };
        return self.scope.on_rotate(tree, lambda -> int { return self.checked(receive); });
    }

    def on_drop_files(tree: El, handler: Callable[[FileDropSnapshot], int]) -> El {
        receive = lambda -> int { return handler(self.scope.take_file_drop()); };
        return self.scope.on_drop_files(tree, lambda -> int { return self.checked(receive); });
    }

    def on_focus(tree: El, handler: Callable[[bool], int]) -> El {
        receive = lambda (focused: bool) -> int {
            return self.checked(lambda -> int { return handler(focused); });
        };
        return self.scope.on_focus(tree, receive);
    }
}
