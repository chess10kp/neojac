"""Greywake, a time trial with input recording and scene inspection."""
import from gameview { GameView, ActionMap }
import from js { js_import }
import "./harbor.css";

obj Rival {
    has lane: int,
        trip: Voyage,
        model: any,
        past: list[int] = [];
}

obj Fleet {
    has seat: Seat,
        operation: str = "poll",
        phase: str = "Lobby",
        streams: list[list[int]] = [],
        lanes: list[int] = [],
        tick: int = 0,
        current: int = 0,
        latency: int = 0;
}

obj Helm {
    has world: Harbor,
        link: GameView,
        controls: ActionMap,
        mode: str = "Paused",
        fleet: Fleet | None = None,
        rivals: list[Rival] = [],
        panel: any = None,
        wheel: any = None,
        boarding: bool = False,
        drag: any = None,
        past: list[int] = [],
        last: float = 0.0,
        left: float = 0.0,
        samples: list[float] = [],
        bell: any = None,
        hud: any = None,
        gamepads: bool = True,
        prompt: str = "WASD",
        dirty: bool = True,
        shot: str = "",
        matched: any = None;

    def setup;
    def input_mode(label: str);
    def action(name: str);
    def pad;
    def controller -> int;
    def races;
    def show_race(message: str);
    async def board(create: bool);
    async def exchange(room: Fleet);
    def receive(room: Fleet, packet: Packet);
    def sail_together(room: Fleet);
    def retire(room: Fleet, message: str);
    def network -> any;
    def rival(lane: int) -> Rival;
    def dispose(rival: Rival);
    def clear_rivals;
    def valid_log(moves: any) -> bool;
    def valid_crew(crew: any) -> bool;
    def load_crew(crew: any);
    def place(rival: Rival);
    def chime;
    def resize;
    def step;
    def seek(tick: int);
    def pilot -> int;
    def play(mode: str);
    def event(e: any);
    def compare(take: any);
    def handle(msg: any);
    def snapshot -> any;
    def frame(now: float);
}

async def start;

with entry {
    setTimeout(lambda { start() }, 0);
}
