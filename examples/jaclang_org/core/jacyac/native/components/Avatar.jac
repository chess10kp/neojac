"""A user's round avatar: the profile picture when there is one, else the handle's
initial on a plain disc."""

import from "@jac/mobui" { Image, View, Text }

def Avatar(username: str, size: int, avatars: dict[str, str]) -> JsxElement;
