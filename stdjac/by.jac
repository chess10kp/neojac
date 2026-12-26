"""What a `by` call is: its call, tools, choices and streams, the JSON schema of a
result, and the files shown to a model."""

import from jaclang.comptime {
    Kind,
    apply,
    args_type,
    fields,
    get_field,
    holds,
    kind,
    members,
    only_reads,
    params,
    returns,
    sendable,
    type_args,
}

import from neojac {
    def __sem(f: any) -> str;
}

import from common.contract { ByEnd, ByError, ByEvent, ByEventKind, ByMisfit, ByUsage }

obj:pub Shown {
    has value: any,
        files: list[tuple[any, dict[str, any]]] = [];
}

obj:pub NoFile {}

obj:pub ByTool {
    has name: str,
        doc: str = "",
        schema: dict[str, any] = {},
        call: Callable[[dict[str, any]], Shown],
        alone: bool = True;
}

obj:pub ByCall {
    has name: str,
        doc: str = "",
        args: dict[str, any] = {},
        arg_docs: dict[str, str] = {},
        files: dict[str, any] = {},
        result_schema: dict[str, any] = {},
        decode: Callable[[any], any] | None = None;

    def shows(part: Shown) -> any;
}

obj:pub By {
    def invoke(call: ByCall) -> any abst;
}

obj:pub ByChoice {
    has name: str,
        asker: dict[str, any] = {},
        at: dict[str, any] = {},
        options: list[dict[str, any]] = [],
        files: dict[str, any] = {};
}

obj:pub ByChooser {
    def choose(choice: ByChoice) -> list[int] abst;
}

obj:pub ByWay {
    has of: Callable[[any], Shown | None];
}

obj:pub ByStreams {
    def stream(call: ByCall) -> Iterator[ByEvent] abst;
}

comptime NO_SCHEMA: str = "a `by` result's type has no JSON schema: no any, bytes, "
    "tuple, walker or function value";
def:pub schema[T] -> dict[str, any];
def schema_in[T](within: list[any]) -> dict[str, any];
def object_schema[T](within: list[any]) -> dict[str, any];
def:pub described(schema: dict[str, any], doc: str) -> dict[str, any];
comptime NO_FILE: str = "a File is shown to a model, which makes none: a `by` "
    "function's result holds no File, and neither does a tool's parameter";
def:pub shown[F, T](v: T) -> Shown;
def name_files(files: dict[str, any], parts: list[Shown]);
def named(parts: list[Shown]) -> dict[str, any];
def:pub by_tool[F](comptime f: any, name: str) -> ByTool;
def:pub by_method[F, T](comptime m: any, target: T, name: str) -> ByTool;
def:pub by_call[R, F](
    comptime f: any, name: str, b: dyn By, args: dict[str, Shown]
) -> R;
def docs_of(comptime f: any, args: dict[str, Shown]) -> dict[str, str];
def:pub by_stream(
    comptime f: any, name: str, b: dyn ByStreams, args: dict[str, Shown]
) -> Iterator[ByEvent];
def:pub by_shown[F, T](x: T, name: str, means: str) -> Shown;
def:pub by_way[E, F](name: str, means: str) -> ByWay;
def:pub by_choose[F, N: Node](
    chooser: dyn ByChooser,
    name: str,
    asker: Shown,
    at: Node,
    at_shown: Shown,
    kind: str,
    means: str,
    options: list[N],
    ways: list[ByWay],
) -> list[N];
