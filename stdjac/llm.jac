"""`by llm()`: the model the bound `llm` plugin answers with, asked in rounds of tool
calls, with its usage reported."""

import json;
import threading;
import time;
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
import from llm.contract { Message, Model, ModelReply, ModelRequest, Stop }

enum IterationAction {
    CONTINUE = "continue",
    ABORT_WITH_SUMMARY = "abort",
}

glob _models: dict[str, dyn Model] = {},
     _models_lock: threading.RLock = threading.RLock();

obj IterationContext {
    has iteration: int = 0,
        usage: ByUsage = ByUsage();
}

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
        model: str = "",
        key: str = "";

    def invoke(call: ByCall) -> any;
    def stream(call: ByCall) -> Iterator[ByEvent];
    def choose(choice: ByChoice) -> list[int];
    def answer(call: ByCall, live: bool) -> Iterator[ByEvent];
    def rounds(call: ByCall, live: bool, running: Running) -> Iterator[ByEvent];
    def run_tools(named: dict[str, ByTool], uses: list[Part]) -> list[tuple[Part, Shown
        | None]];
    def saw(event: ByEvent);
    def check(result: any);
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
def kept_message(m: Message) -> Message;
def opens_turn(m: Message) -> bool;
def latest_turns(history: list[Message], most: int) -> list[Message];
