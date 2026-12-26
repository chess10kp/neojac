impl held_at[T](of: ConcurrentDict[str, T], key: str) -> T | None {
    try {
        return of[key];
    } except KeyError {
        return None;
    }
}

impl take_at[T](of: ConcurrentDict[str, T], key: str) -> T | None {
    try {
        return of.pop(key);
    } except KeyError {
        return None;
    }
}

impl text_at(of: ConcurrentDict[str, str], key: str) -> str {
    found = held_at(of, key);
    return found if found is not None else "";
}
