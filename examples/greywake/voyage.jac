"""Steering and navigation at sixty simulation ticks per second."""

obj Gate {
    has x: float,
        z: float,
        name: str;
}

obj Checkpoint {
    has tick: int,
        data: any,
        tiles: dict[str, float],
        hits: list[int],
        contacts: list[Contact];
}

obj Voyage {
    has basin: Basin,
        x: float = 0.0,
        z: float = 21.0,
        yaw: float = 0.0,
        speed: float = 0.0,
        tick: int = 0,
        lit: int = 0,
        won: bool = False,
        hits: list[int] = [],
        route: list[Gate] = [
            Gate(x=-3.0, z=12.0, name="Buoy 1"),
            Gate(x=-1.0, z=4.0, name="Buoy 2"),
            Gate(x=5.0, z=-4.0, name="Buoy 3"),
            Gate(x=10.0, z=-10.0, name="Harbor dock"),
        ],
        saves: list[Checkpoint] = [];

    def step(steer: int, motor: int);
    def input(packed: int);
    def record;
    def fork;
    def seek(tick: int, past: list[int]);
    def sync;
    def target -> str;
}
