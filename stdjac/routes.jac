"""`@restspec` routes: each function's method and path, its arguments read from a
request, and its result as the answer."""

import json;
import urllib.parse;
import from jaclang.comptime {
    Kind,
    apply,
    args_type,
    holds,
    kind,
    note,
    noted,
    params,
    restore,
    returns,
    sendable,
    set_field,
}
import from markup { Markup }
import from store.contract { StoreConflict }
import from transport.contract { Request, Response }

enum HTTPMethod {
    GET = "GET",
    POST = "POST",
    PUT = "PUT",
    PATCH = "PATCH",
    DELETE = "DELETE",
}

comptime def restspec(
    f: Callable,
    method: HTTPMethod,
    path: str,
    produces: str | None = None,
    envelope: bool | None = None,
    headers: dict[str, str] | None = None,
);

comptime def route_shape(path: str) -> str;
comptime def shapes_meet(a: str, b: str) -> bool;

obj:pub RestRoute {
    has method: HTTPMethod,
        path: str,
        shape: str,
        produces: str,
        envelope: bool,
        headers: dict[str, str] | None,
        markup: bool,
        whole: bool,
        replies: bool,
        module: str,
        name: str,
        takes: list[str],
        texts: list[str],
        run: Callable[[dict[str, any], Request], any];
}

glob _routes: list[RestRoute] = [],
     _routes_read: list[bool] = [];
def:pub routes -> list[RestRoute];
def:pub route_of(method: str, path: str) -> tuple[RestRoute, dict[str, str]] | None;
def parts_of(shape: str, path: str, route: str) -> dict[str, str] | None;
def:pub route_answer(
    r: RestRoute, parts: dict[str, str], asked: Request, caller: str, trusted: bool
) -> Response;
def route_args(r: RestRoute, query: str, body: bytes) -> tuple[dict[str, any], str];
def given_value(r: RestRoute, name: str, text: str) -> any;
comptime def path_holes(path: str) -> list[str];
comptime def takes_param(f: Callable, name: str) -> bool;
comptime def holes_distinct(holes: list[str]) -> bool;
def route_run(
    r: RestRoute,
    e: Endpoint | None,
    given: dict[str, any],
    asked: Request,
    caller: str,
    trusted: bool,
) -> tuple[int, bytes];
def body_of(r: RestRoute, out: any) -> Response;
def kept_events(path: str, caller: str, events: Iterator[bytes]) -> Iterator[bytes];
