"""How an app's program starts and serves: its data opened, each request dispatched, its
scheduled work, a window or a job."""

import datetime;
import html;
import json;
import os;
import signal;
import socket;
import sys;
import threading;
import urllib.parse;
import from common.contract { DataError }
import from schedule.contract { Scheduled }
import from store.contract { Store }
import from transport.contract {
    CannotListen,
    Claim,
    Request,
    Response,
    Tick,
    json_fail,
}

glob _relaunch: list[bool] = [],
     _again: list[Callable[[], None]] = [],
     _serving: list[bool] = [],
     _served: list[bool] = [],
     _window: list[str] = [],
     _work: list[list[Scheduled]] = [];
def app_route(r: Request) -> Response;
def driven(got: Response, driver: str) -> Response;
def shown_path(path: str) -> str;

glob FRESH: str = "JAC_FRESH";

glob DEV_LISTEN: str = "JAC_DEV_LISTEN",
     DEV_SERVED: str = "JAC_DEV_SERVED",
     DEV_DRIVER: str = "JAC_DEV_DRIVER",
     HEAD_OPENS: str = "<head",
     SERVES_WINDOW: str = "JAC_SERVES_WINDOW";

obj CannotStart(Exception) {
    has why: str;
}

glob LISTEN_AT: str = "127.0.0.1:8000";
def claim_address(window: bool, at: str) -> tuple[Claim, str];
def open_data(callers: bool);
def opened(what: str, opening: Callable[[], bool]) -> bool;
def set_aside(d: str);
def:pub in_process(
    path: str, body: bytes, caller: str, trusted: bool
) -> tuple[int, bytes];
def:pub space_scheduled -> list[Scheduled];
def handle(r: Request) -> Response;

def reply_of(got: tuple[int, bytes]) -> Response;
def stream_of(got: tuple[int, bytes, Iterator[bytes] | None]) -> Response;
def too_often(seconds: int) -> Response | None;
def files_request(r: Request, caller: str, trusted: bool) -> Response;
def dispatch(r: Request, caller: str, trusted: bool) -> Response;
def refuse_unserved;

obj ThreadTurns(Turns) {
    has ready: any = threading.Condition(threading.RLock()),
        loop: int = threading.get_ident();

    def take(work: Callable[[], None]);

    def rest;

    def wake;

    def waits -> bool;
}

def start;
def:pub serve(at: str = "", listening: Callable[[str], None] | None = None);
def:pub stop_serving;
def served(at: str, listening: Callable[[str], None] | None);
def serving(
    window: bool,
    at: str,
    listening: Callable[[str], None] | None,
    told: Callable[[str], None] | None,
    again: Callable[[], None] | None,
);
def heard_at(
    url: str,
    host: str,
    listening: Callable[[str], None] | None,
    told: Callable[[str], None] | None,
);
def serve_window(told: str, listening: Callable[[str], None] | None);
def told_window(link: any, said: str);
def starter_gone(link: any);
def stopped_as_asked;
def ready -> list[Scheduled];
def readied -> list[Scheduled];

glob _server_host: bool = register_server_host(
    ServerHost(
        served=lambda { served("", None); },
        serves_window=lambda -> bool { return len(_window) > 0; },
    ),
);

with entry {
    try {
        start();
    } except CannotStart as e {
        sys.stderr.write(e.why + "\n");
        sys.exit(1);
    }
}
