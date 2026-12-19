"""The box a post or a reply is written in: avatar, text, characters left, and a post
button off while invalid."""

import from "@jac/mobui" { View, Text, Pressable, TextInput, ActivityIndicator }

def Composer(
    avatars: dict[str, str],
    username: str,
    placeholder: str,
    value: str,
    onChange: Callable[[str], None],
    onPost: Callable[[], Coroutine[any, any, None]],
    busy: bool = False,
    buttonLabel: str = "Post",
) -> JsxElement;
