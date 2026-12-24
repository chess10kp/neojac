"""The islands, beacon and shipping channel for play and inspection."""
import from webgpu { renderer_info }

obj Harbor {
    has trip: Voyage,
        api: any,
        gull: any = None,
        wings: any = None,
        motion: any = None,
        wingbeat: any = None,
        seconds: any = None,
        graphics: any = None,
        lost: bool = False,
        samples: list[float] = [],
        epoch: int = 0,
        pending: bool = False,
        frames: int = 0,
        renderer: any = None,
        scene: any = None,
        camera: any = None,
        chosen: str = "light",
        items: any = None,
        lens: any = None,
        dome: any = None,
        region: any = None,
        cells: dict[str, Cell] = {},
        levels: list[any] = [],
        ground_finish: any = None,
        center: str = "",
        loaded: int = 0,
        discarded: int = 0,
        water: any = None,
        outline: any = None,
        beam: any = None,
        sail: any = None,
        crate: any = None,
        collisions: any = None,
        aim: any = None,
        radius: float = 38.0,
        azimuth: float = -0.12,
        pitch: float = 0.12,
        view: str = "Orbit",
        layer: str = "Lit",
        ticks: int = 0,
        isolated: bool = False;

    async def open(failure: any);
    def group(
        id: str,
        title: str,
        category: str,
        region: str,
        x: float,
        y: float,
        z: float,
        behavior: str,
    ) -> any;
    def solid(
        parent: any, geometry: any, color: str, x: float, y: float, z: float
    ) -> any;
    def sky;
    def hills;
    def stream;
    def tile(x: int, z: int, steps: int) -> Cell;
    def surface(steps: int) -> any;
    def streaming -> any;
    def tower;
    def route;
    def boat;
    def physics;
    def ocean;
    def select_at(x: float, y: float);
    def bounds -> any;
    def frame_item;
    def home;
    def draw;
    def flight;
    def glide(seconds: float);
    def render;
    def measure;
    def reset;
    def profile -> any;
    def describe -> list[any];
    def layers;
    def pose -> any;
    def valid_pose(p: any) -> bool;
    def restore(p: any);
}
