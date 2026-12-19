"""Whom a post shows: a display name, or the handle when there is none, and each
profile's avatar URL by username."""

def name_of(display_name: str, username: str) -> str;
def avatars_of(profiles: list[Profile]) -> dict[str, str];

def avatar_of(avatars: dict[str, str], username: str) -> str;
