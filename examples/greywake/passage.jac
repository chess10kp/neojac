"""Play and scrub the Beacon Sound camera sequence on WebGPU."""
import from webgpu { WebGPU, ViewHistory }
import from gameview { GameView, SequenceClock }
import "./passage.css";

obj Screening {
    has player: WebGPU,
        link: GameView,
        temporal: ViewHistory,
        tick: int = 0,
        mode: str = "Sequence",
        selection: str = "Atmosphere",
        items: list[any] = [],
        position: float = -1.0,
        clock: SequenceClock = SequenceClock(),
        submitted: float = 0.0,
        completions: list[float] = [],
        matched: any = None,
        history: list[float] = [],
        still: str = "",
        pending: int = 0,
        panel: any = None;
    def launch;
    def controls;
    def key(event: any);
    def frame(now: float);
    def capture(tick: int) -> str;
    def draw(position: float, measure: bool = False);
    def play(mode: str);
    def seek(tick: int);
    def command(msg: any);
    def snapshot -> any;
}

def stop(link: GameView, error: any);
async def start;

with entry {
    setTimeout(lambda { start() }, 0);
}
