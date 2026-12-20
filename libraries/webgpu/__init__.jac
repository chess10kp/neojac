"""Play a cooked Jac frame plan on a browser WebGPU device."""
glob QUERY_LIMIT: int = 4096,
     TARGETS: dict[str, str] = {
         "rgba8": "rgba8unorm",
         "rgba16f": "rgba16float",
         "r16f": "r16float",
     };

def renderer_info(adapter: any, device: any) -> dict[str, any];

obj Scratch {
    has targets: set[str] = set(),
        elements: int = 0,
        commands: int = 0,
        indices: any = None,
        draws: any = None,
        owner: int = -1;
}

obj Compacted {
    has scratch: Scratch,
        runs: list[tuple[str, int, int]],
        table: any,
        x: int,
        y: int,
        group: any = None;
}

obj:pub ViewHistory {
    has browser: any,
        pattern: any,
        previous: dict[str, float] = {},
        sample: int = 0;
    def reset;
    def advance(values: dict[str, float]);
}

obj:pub WebGPU {
    has browser: any,
        canvas: any,
        device: any = None,
        context: any = None,
        adapter: any = None,
        plan: any = None,
        chunks: list[any] = [],
        samples: any = None,
        blended: any = None,
        pages: list[any] = [],
        length: int = 0,
        stride: int = 0,
        resources: dict[int, any] = {},
        views: dict[int, any] = {},
        layered: dict[int, any] = {},
        flipped: dict[int, any] = {},
        alternates: dict[str, dict[str, any]] = {},
        parity: int = 0,
        submitted: bool = False,
        retained: dict[int, list[bool]] = {},
        reused: set[str] = set(),
        filters: dict[int, any] = {},
        atlases: dict[int, any] = {},
        targets: dict[str, dict[str, any]] = {},
        preparation: any = None,
        pipelines: list[any] = [],
        groups: list[list[any]] = [],
        uniform: list[any] = [],
        params: list[any] = [],
        bounds: dict[int, any] = {},
        indirect: dict[int, any] = {},
        compactor: any = None,
        compact: dict[int, Compacted] = {},
        consumers: dict[str, list[int]] = {},
        bundles: dict[int, list[list[tuple[str, int, any]]]] = {},
        index: any = None,
        error: str = "",
        unsupported: bool = False,
        triangles: int = 0,
        draws: int = 0,
        timestamps: list[any] = [],
        resolve: any = None,
        reader: any = None,
        busy: bool = False,
        durations: list[float] = [],
        timings: list[any] = [],
        buffer_bytes: int = 0,
        texture_bytes: int = 0,
        max_plan_bytes: int = 536870912;
    def stats -> dict[str, any];
    async def batch_counts(view: str) -> list[int];
    def reset_timings;
    def stamp(labels: list[str], name: str) -> dict[str, any];
    def measure(labels: list[str]);

    def allocate_buffer(options: any) -> any;
    def allocate_texture(options: any) -> any;
    def buffer(chunk: int, usage: int) -> any;
    def minifier(fmt: str) -> any;
    def downsample(image: any, sampler: any, pipeline: any);
    def images;
    def tile(
        index: int,
        x: int,
        y: int,
        width: int,
        height: int,
        rgba: any,
        level: int = 0,
        plane: int = 0,
    );
    def patch(index: int, first: int, data: any);
    def target(spec: any, depths: dict[str, any]);
    async def compile;
    def layout(
        task: any, index: int, modules: list[any], entries: dict[int, any]
    ) -> dict[str, any];
    def bind(pipeline: any, entries: dict[int, any]);
    def visibility_shader -> any;
    def plan_visibility;
    def prepare_visibility(task: any, scratch: Scratch) -> Compacted;
    def pack_visible(encoder: any, target: str, timed: bool, labels: list[str]);
    def record(index: int, task: any);
    def seek_tiles(tick: int);
    def sample(position: float) -> tuple[dict[str, float], set[str]];
    def frame(
        values: dict[str, float],
        hidden: set[str] | None = None,
        reset_history: bool = False,
    );
    def close;
    def requirements -> dict[str, int];
    async def unpack(data: any) -> any;
    async def prepare(data: any);
    async def open(data: any);
}
