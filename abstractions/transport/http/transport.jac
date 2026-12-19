"""`transport` over HTTP: requests sent to other apps, and the server that answers them,
with streams and CORS."""

import concurrent.futures as cf;
import http.client;
import ipaddress;
import os;
import queue;
import re;
import selectors;
import socket;
import threading;
import time;
import urllib.request;
import from urllib.error { HTTPError }
import from common.contract { Host }
import from transport.contract {
    CannotListen,
    Claim,
    Request,
    Response,
    Tick,
    Transport,
    json_fail,
}

glob MAX_HEAD: int = 1048576,
     MAX_BODY: int = 16777216,
     MAX_CONNECTIONS: int = 512,
     REQUEST_SECONDS: float = 60.0,
     LINGER_SECONDS: float = 2.0,
     FINISH_SECONDS: float = 10.0,
     PREFLIGHT_SECONDS: int = 7200,
     METHODS: str = "GET, HEAD, POST, PUT, PATCH, DELETE",
     SENT_HEADERS: tuple[str, str] = ("Authorization", "Content-Type"),
     MAX_CALLS: int = 256,
     NO_PING: int = 0,
     CONTINUE: int = 1,
     EVENT: int = 2,
     KEEPALIVE_SECONDS: float = 15.0;

obj Refused(Exception) {
    has status: int,
        detail: str;
}

def parse_request(buf: bytes) -> Request | None;
def reads_interim(buf: bytes) -> bool;
def write_response(
    conn: any,
    r: Response,
    reason: str,
    head_only: bool = False,
    headers: dict[str, str] | None = None,
);
def respond(handle: Callable[[Request], Response], req: Request) -> Response;
def client_of(headers: dict[str, str], peer: str, named: str) -> str;
def origins_of(listed: str) -> list[str];
def allowed_origin(req: Request, origins: list[str]) -> str;
def crossed(
    headers: dict[str, str], req: Request, origins: list[str]
) -> dict[str, str];
def preflight(req: Request, origins: list[str]) -> Response | None;

type Progress = queue.SimpleQueue[tuple[int, float]];

obj Sending {
    has conn: any,
        turn: threading.Lock,
        progress: Progress,
        result: cf.Future[any],
        phase: int = NO_PING,
        last: float = 0.0;
}

def note_phase(progress: Progress, phase: int);

def answer_on(
    descriptor: int,
    request: bytes,
    client: str,
    origins: list[str],
    handle: imm Callable[[Request], Response],
    reasons: imm dict[int, str],
    turn: threading.Lock,
    progress: Progress,
);
def keep_alive(sending: dict[int, Sending], now: float);
def finish(
    sending: dict[int, Sending],
    work: list[Callable[[], None]],
    turn: threading.Lock,
    woken: any,
    waiting: selectors.BaseSelector,
);
def run_work(work: list[Callable[[], None]], turn: threading.Lock);
def events_of(r: any) -> Iterator[bytes];

obj Bound(Claim) {
    has sock: any;
}

obj HttpTransport(Transport) {
    has client_header: str = "",
        origins: str = "";

    has work: list[Callable[[], None]] postinit,
        wake: list[any] postinit,
        turn: threading.Lock postinit,
        ending: threading.Event postinit;

    def postinit;
    def open(host: dyn Host);
    def send(address: str, r: Request, seconds: float) -> Response;

    def serving -> bool;
    def serves_paths -> bool;

    def notify_loop;
    def on_loop(work: Callable[[], None]);
    def claim(address: str) -> Claim;
    def listen(
        claim: Claim,
        handle: imm Callable[[Request], Response],
        ticks: list[Tick],
        listening: Callable[[str], None],
    );
    def stop;
}
