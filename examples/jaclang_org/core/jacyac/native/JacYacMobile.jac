"""The phone app's root: sign-in until signed in, then the header, an error banner, the
active tab's screen, the tab bar."""

import from "@jac/mobui" {
    View,
    Text,
    StatusBar,
    ActivityIndicator,
    Pressable,
    useWindowDimensions,
}

glob TAB_TITLES: dict[str, str] = {
    "feed": "Home",
    "explore": "Explore",
    "channels": "Channels",
    "ninjaclaw": "ninjaclaw",
    "profile": "Profile",
};

def JacYacMobile(embedded: bool = False) -> JsxElement;
