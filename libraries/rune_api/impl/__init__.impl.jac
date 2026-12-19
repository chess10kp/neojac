impl Col -> El {
    return col();
}

impl Element -> El {
    return el();
}

impl Text(content: str) -> El {
    return text(content);
}

impl Pressable(element: El, handler: Callable[[], int]) -> El {
    return on_press(element, handler);
}
