"""The banner a failed server call shows: its message, a retry button where retrying
helps, and a close button."""

import from "@jac/mobui" { View, Text, Pressable }

def RemoteBanner(
    message: str,
    canRetry: bool,
    onRetry: Callable[[], Coroutine[any, any, None]],
    onDismiss: Callable[[], None],
) -> JsxElement;
