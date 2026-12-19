"""JacYac's Explore tab: every profile with its bio, and a Follow or Unfollow button on
each."""

import from "lucide-react" { Users }

def:pub ExploreTab(
    allProfiles: list[Profile],
    followingIds: list[str],
    myProfileId: str,
    avatars: dict[str, str],
    onFollow: Callable[[str], Coroutine[any, any, None]],
    onUnfollow: Callable[[str], Coroutine[any, any, None]],
    onViewProfile: Callable[[str], Coroutine[any, any, None]],
) -> JsxElement;
