"""`by llm()`: the model the bound `llm` plugin answers with, asked in rounds of tool
calls, with its usage reported."""

import json;
import time;
import from llm.contract {
    ByEnd,
    ByError,
    ByEvent,
    ByEventKind,
    ByUsage,
    Effort,
    Message,
    Model,
    ModelReply,
    ModelRequest,
    ModelTool,
    Part,
    PartKind,
    Reads,
    Stop,
}

enum IterationAction {
    CONTINUE = "continue",
    ABORT_WITH_SUMMARY = "abort",
}

glob _models: dict[str, dyn Model] = {};

obj IterationContext {
    has iteration: int = 0,
        usage: ByUsage = ByUsage();
}

glob _usage_hooks: list[Callable[[ByUsage], None]] = [];
def on_usage(f: Callable[[ByUsage], None]);

obj LLM(By, ByStreams, ByChooser) {
    has max_tokens: int = 4000,
        effort: Effort = Effort.DEFAULT,
        max_react_iterations: int = 8,
        max_output_retries: int = 1,
        tools: list[ByTool] = [],
        on_iteration: any = None,
        system_prompt: str = "",
        conversation: list[Message] | None = None,
        select: any = 1,
        intent: str = "",
        model: str = "";

    def invoke(call: ByCall) -> any;
    def stream(call: ByCall) -> Iterator[ByEvent];
    def choose(choice: ByChoice) -> list[int];
    def answer(call: ByCall, live: bool) -> Iterator[ByEvent];
    def run_tools(named: dict[str, ByTool], uses: list[Part]) -> list[tuple[Part, Shown
        | None]];
}

def llm(
    max_tokens: int = 4000,
    effort: Effort = Effort.DEFAULT,
    max_output_retries: int = 1,
    tools: list[ByTool] = [],
    max_react_iterations: int = 8,
    on_iteration: any = None,
    system_prompt: str = "",
    conversation: list[Message] | None = None,
    select: any = 1,
    intent: str = "",
    model: str = "",
) -> LLM;
def model_of(asker: LLM) -> dyn Model;
def kind_most(kinds: dict[str, int], ctype: str) -> int;
def shown_files(call: ByCall, reads: Reads, names: list[str]) -> list[Part];
def kept_message(m: Message) -> Message;
def opens_turn(m: Message) -> bool;
def latest_turns(history: list[Message], most: int) -> list[Message];
def tool_args(raw: str) -> any;
def run_tool(tool: &ByTool, call_id: str, raw: str) -> tuple[Part, Shown | None];
