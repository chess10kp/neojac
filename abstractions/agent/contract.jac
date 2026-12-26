"""The `agent` contract: `Worker`, which has a coding agent do a whole `Task` and tells
what it does as `ByEvent`s."""

import from common.contract {
    ByError,
    ByEvent,
    Effort,
    Host,
    OfferedTool,
    Part,
    Reads,
    Running,
}

obj AgentSpec {
    has command: list[str] = [],
        dir: str = "",
        env: dict[str, str] | None = None;
}

obj Approval {
    has tool: str,
        kind: str = "",
        args: dict[str, any] = {},
        paths: list[str] = [],
        call_id: str = "";
}

obj NotSignedIn(ByError) {
    has way: str = "";
}

obj Task {
    has name: str,
        spec: AgentSpec,
        running: Running,
        system: str = "",
        prompt: str = "",
        files: list[Part] = [],
        key: str = "",
        session: str = "",
        model: str = "",
        effort: Effort = Effort.DEFAULT,
        seconds: float = 0.0,
        tools: list[OfferedTool] = [],
        needs_tools: bool = True,
        run: Callable[[str, str], tuple[str, bool, list[Part]]],
        allow: Callable[[Approval], bool];
}

obj Worker {
    def open(host: dyn Host) abst;
    def work(task: Task) -> Iterator[ByEvent] abst;
    def connect(task: Task) abst;
    def reads(spec: AgentSpec) -> Reads abst;
    def session_of(key: str) -> str abst;
    def models(key: str) -> list[tuple[str, str]] abst;
    def sign_in(spec: AgentSpec, by_key: bool) -> bool abst;
    def forget(key: str) abst;
    def close(spec: AgentSpec) abst;
}
