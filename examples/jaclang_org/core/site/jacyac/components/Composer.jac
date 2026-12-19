"""The post composer: an avatar, a text box, a ring counting down the characters left,
and the post button."""

def:pub Composer(
    avatar: str,
    avatarAlt: str,
    placeholder: str,
    value: str,
    onChange: Callable[[str], None],
    onPost: Callable[[], Coroutine[any, any, None]],
    busy: bool = False,
    rows: int = 3,
    buttonLabel: str = "Post",
    showCharRing: bool = False,
) -> JsxElement;
