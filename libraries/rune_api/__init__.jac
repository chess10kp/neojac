"""Expose typed Jac wrappers around Rune's public element API."""

def Col -> El;

def Element -> El;

def Text(content: str) -> El;

def Pressable(element: El, handler: Callable[[], int]) -> El;
