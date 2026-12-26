"""What every plugin may use, whatever it fills.

The `Host` it is opened with, a `Secret` by its variable, `DataError`, and what a `by`
call says as it is answered.
"""

import from threading { Event, Lock }

obj Secret {
    has variable: str = "";
}

obj Host {
    def data_dir -> str abst;
    def upgraded(what: str) abst;
    def secret(s: Secret) -> str abst;
}

obj DataError(Exception) {
    has path: str,
        problem: str;

    def __str__ -> str;
}

enum Effort {
    DEFAULT = "",
    LOW = "low",
    MEDIUM = "medium",
    HIGH = "high",
}

enum PartKind {
    TEXT = "text",
    TOOL_CALL = "tool_use",
    TOOL_RESULT = "tool_result",
    KEPT = "kept",
    MEDIA = "media",
}

obj Part {
    has kind: PartKind,
        text: str = "",
        id: str = "",
        name: str = "",
        input: str = "",
        failed: bool = False,
        data: bytes = b"",
        ctype: str = "";
}

obj Reads {
    has kinds: dict[str, int] = {},
        most: int = 0,
        files: int = 0;
}

obj OfferedTool {
    has name: str,
        doc: str,
        schema: dict[str, any],
        reads: bool = False;
}

obj ByUsage {
    has requests: int = 0,
        input_tokens: int = 0,
        output_tokens: int = 0,
        cache_read_tokens: int = 0,
        cache_write_tokens: int = 0,
        seconds: float = 0.0,
        model: str = "",
        cost: float | None = None;
    def add(more: ByUsage);
}

enum ByEventKind {
    TEXT = "text",
    TOOL_CALL = "tool_call",
    TOOL_RESULT = "tool_result",
    USAGE = "usage",
    DONE = "done",
    THINKING = "thinking",
    PLAN = "plan",
}

enum ByEnd {
    ANSWERED = "answered",
    STOPPED = "stopped",
    ROUNDS = "rounds",
    CUT = "cut",
}

obj ByEvent {
    has kind: ByEventKind,
        text: str = "",
        tool: str = "",
        call_id: str = "",
        args: dict[str, any] = {},
        result: str = "",
        tool_kind: str = "",
        failed: bool = False,
        usage: ByUsage | None = None,
        ended: ByEnd = ByEnd.ANSWERED,
        value: any = None;
}

obj ByError(Exception) {
    has why: str = "";
}

obj ByMisfit(ByError) {}

obj Running {
    has key: str,
        stopping: Event = Event(),
        turn: Lock = Lock(),
        hearing: bool = False,
        told: list[str] = [];

    def tell(text: str) -> bool;
    def listen;
    def next_told(closing: bool) -> str;
}
