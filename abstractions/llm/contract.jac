"""The `llm` contract: `Model`, which answers a `ModelRequest` of messages and tools
with a stream of `ByEvent`s."""

import from common.contract { ByEvent, ByUsage, Effort, Host, OfferedTool, Part, Reads }

obj Message {
    has role: str,
        parts: list[Part] = [];
}

obj ModelRequest {
    has system: str,
        messages: list[Message],
        tools: list[OfferedTool] = [],
        result_schema: dict[str, any] | None = None,
        max_tokens: int = 4000,
        effort: Effort = Effort.DEFAULT,
        answer_now: bool = False,
        live: bool = False,
        model: str = "";
}

enum Stop {
    END = "end",
    TOOLS = "tools",
    MAX_TOKENS = "max_tokens",
    REFUSED = "refused",
}

obj ModelReply {
    has message: Message,
        stop: Stop = Stop.END,
        usage: ByUsage = ByUsage();
}

obj Model {
    def open(host: dyn Host) abst;
    def ask(request: ModelRequest) -> Iterator[ByEvent] abst;
    def reads -> Reads abst;
}
