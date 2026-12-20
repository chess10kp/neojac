"""Camera controls, animation time and inspection state shared by both players."""
import math;

obj Camera {
    has yaw: float = 0.0,
        pitch: float = 0.235,
        roll: float = -0.18,
        zoom: float = 1.0,
        playing: bool = True,
        phase: float = 0.0,
        dragging: bool = False,
        last_x: float = 0.0,
        last_y: float = 0.0,
        space: bool = False,
        selected: str = "Orbit",
        mode: str = "Orbit",
        step: bool = False,
        tick: int = 0;
    def command(op: str, value: any);
    def snapshot(items: list[any]) -> dict[str, any];
    def update(keys: set[int], drag: bool, x: float, y: float, elapsed: float);
    def parameters(dt: float) -> dict[str, float];
}

def notes -> dict[str, str];
