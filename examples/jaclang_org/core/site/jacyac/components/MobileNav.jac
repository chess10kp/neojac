"""JacYac's tab bar at the bottom of small screens, with the notification count on the
profile button."""

import from "lucide-react" { Home, Compass, Hash, User, BookOpen, Bot }

def:pub MobileNav(
    activeTab: str,
    notifCount: int,
    onNavigate: Callable[[str], Coroutine[any, any, None]],
) -> JsxElement;
