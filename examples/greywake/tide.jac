"""Rigid hulls, buoyancy and collision events for the navigation channel."""

obj Contact {
    has tick: int,
        other: str,
        speed: float;
}

obj Basin {
    has engine: any,
        space: any = None,
        queue: any = None,
        hull: any = None,
        freight: any = None,
        shapes: any = None,
        zone: str = "",
        tiles: dict[str, float] = {},
        contacts: list[Contact] = [];

    def open;
    def close;
    def body(id: str, x: float, y: float, z: float, shape: any, mobile: bool) -> any;
    def terrain;
    def restore(data: any, tiles: dict[str, float]);
    def lift(body: any, half_width: float, half_length: float, seconds: float) -> float;
    def sail(turn: int, power: int, tick: int);
    def heading -> float;
    def hit(a: float, b: float, started: bool, tick: int, speed: float);
    def inspect -> any;
}
