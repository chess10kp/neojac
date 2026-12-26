"""What the answerers of a `by` call share: files shown, tools run, a typed reply read,
and the calls that are running."""

import json;
import uuid;
import from threading { Lock }
import from common.contract {
    ByEnd,
    ByError,
    ByEvent,
    ByEventKind,
    ByMisfit,
    ByUsage,
    OfferedTool,
    Part,
    PartKind,
    Reads,
    Running,
}

glob _running: dict[str, Running] = {},
     _running_lock: Lock = Lock(),
     _usage_hooks: list[Callable[[ByUsage], None]] = [];

obj Handle {
    has key: str;

    def stop;
    def tell(text: str) -> bool;
}

def begun(key: str) -> tuple[str, Running];
def running_as(key: str) -> list[Running];
def over(id: str);
def on_usage(f: Callable[[ByUsage], None]);
def spent(used: ByUsage);
def told_of(call: ByCall, before: str) -> str;
def halted(name: str, text: str, live: bool) -> ByEvent;
def offered(tools: list[ByTool]) -> list[OfferedTool];
def kind_most(kinds: dict[str, int], ctype: str) -> int;
def shown_files(call: ByCall, reads: Reads, names: list[str]) -> list[Part];
def tool_args(raw: str) -> any;
def run_tool(tool: &ByTool, call_id: str, raw: str) -> tuple[Part, Shown | None];
def misfit(name: str, who: str, why: str, text: str) -> ByMisfit;
def last_json(text: str) -> any;
