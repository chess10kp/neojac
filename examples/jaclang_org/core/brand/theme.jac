"""The light or dark theme a component is drawn in, kept in local storage and switched
for every listener at once."""

import from "@jac/runtime" { __getLocalStorage, __setLocalStorage }

glob listeners: list[Callable[[bool], None]] = [];

obj Theme {
    has dark: bool,
        colors: Colors,
        toggle: Callable[[], None];
}

def useTheme -> Theme;
