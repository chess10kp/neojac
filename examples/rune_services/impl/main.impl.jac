impl check(ok: bool, label: str) {
    if not ok {
        raise RuntimeError(label);
    }
}
