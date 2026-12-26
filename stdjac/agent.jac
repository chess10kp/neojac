"""`by Agent(...)`: a coding agent does the whole task with its own tools, and its
answer is the function's result."""

import json;
import time;
import uuid;
import from agent.contract { AgentSpec, Approval, NotSignedIn, Task, Worker }
import from common.contract {
    ByEnd,
    ByError,
    ByEvent,
    ByEventKind,
    ByUsage,
    Effort,
    Part,
    PartKind,
    Running,
}

glob _workers: list[dyn Worker] = [];
def worker -> dyn Worker;

obj Agent(By, ByStreams) {
    has spec: AgentSpec = AgentSpec(),
        key: str = "",
        session: str = "",
        model: str = "",
        effort: Effort = Effort.DEFAULT,
        seconds: float = 0.0,
        tools: list[ByTool] = [],
        needs_tools: bool = True,
        system_prompt: str = "",
        max_output_retries: int = 1,
        once: bool postinit;

    def postinit;
    def allow(ask: Approval) -> bool;
    def saw(event: ByEvent);
    def check(result: any);

    def invoke(call: ByCall) -> any;
    def stream(call: ByCall) -> Iterator[ByEvent];
    def answer(call: ByCall, live: bool) -> Iterator[ByEvent];
    def tasks(call: ByCall, live: bool, running: Running) -> Iterator[ByEvent];
    def task(name: str, running: Running) -> Task;
    def give(call: ByCall, name: str, raw: str) -> tuple[str, bool, list[Part]];

    def connect;
    def session_id -> str;
    def models -> list[tuple[str, str]];
    def sign_in(by_key: bool = False) -> bool;
    def stop;
    def tell(text: str) -> bool;
    def reset;
    def close;
}
