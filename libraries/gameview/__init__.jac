"""Connect a running browser game to its parent's Game Studio inspector."""

obj SequenceClock {
    has first: int = 0,
        origin: float = -1.0;
    def position(now: float, hz: int) -> float;
}

obj ActionMap {
    has bindings: dict[str, str],
        buttons: list[tuple[int, str]] = [],
        sticks: list[tuple[int, str, str]] = [],
        active: dict[str, str] = {},
        sampled: dict[str, str] = {};
    def poll(pads: any) -> list[str];
    def key(e: any) -> str;
    def pointer(e: any, action: str) -> str;
    def axis(negative: str, positive: str) -> int;
    def clear;
}

obj GameView {
    has browser: any,
        origin: str,
        describe: any = None,
        command: any = None,
        listening: bool = False,
        failure: str = "",
        host: str = "",
        channel: str = "",
        serial: int = 0;

    def listen(describe: any, command: any);
    def fail(message: str);
    def attach;
    def receive(e: any);
    def publish(request: int = 0);
}
