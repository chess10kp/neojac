"""A value of a `ConcurrentDict` that may be missing, looked up or taken in one step."""

import from threading { ConcurrentDict }

def held_at[T](of: ConcurrentDict[str, T], key: str) -> T | None;
def take_at[T](of: ConcurrentDict[str, T], key: str) -> T | None;
def text_at(of: ConcurrentDict[str, str], key: str) -> str;
