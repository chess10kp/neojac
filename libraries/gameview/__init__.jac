"""Connect a running browser game to its parent's Game Studio inspector."""

obj GameView {
    has browser: any,
        origin: str,
        describe: any,
        command: any,
        host: str = "",
        channel: str = "",
        serial: int = 0;

    def listen;
    def receive(e: any);
    def publish(request: int = 0);
}
