"""One thread for each agent program: it owns the connection, callers ask by message.

`line_of` gives the running program of a spec, started if it is not up, by a name that
is its own while it runs, and with a claim on it, which `line_free` gives back: a
program ends with its last claim, under the lock that hands it out, and `line_end`
returns once it and what it started are gone. What a caller sends
is put in the program's inbox. What the agent says is put in a mailbox: a reply in the
one its call named, and a session's updates and requests in the session's.
"""

import hashlib;
import json;
import os;
import secrets;
import tempfile;
import threading;
import time;
import from queue { Empty, SimpleQueue }
import from threading { ConcurrentDict, Event }
import from acpwire {
    ACP_AUTH_REQUIRED,
    ACP_NO_METHOD,
    ACP_VERSION,
    WIRE_ENDED,
    WIRE_SAID,
    Wire,
    message_of,
    permitted,
}
import from agent.contract { AgentSpec, NotSignedIn }
import from common.contract { ByError }

glob LINE_TICK: float = 0.1,
     LINE_BEGINS: float = 180.0,
     LINE_CALL: str = "call",
     LINE_PUT: str = "put",
     LINE_CLOSE: str = "close";

glob ERROR_LOST: int = -1,
     ERROR_LATE: int = -2;

obj Halted(ByError) {}

glob programs: ConcurrentDict[str, str] = ConcurrentDict[str, str](),
     inboxes: ConcurrentDict[str, SimpleQueue[tuple[str, str]]] = ConcurrentDict[str, SimpleQueue[tuple[str, str]]](),
     dirs: ConcurrentDict[str, str] = ConcurrentDict[str, str](),
     hellos: ConcurrentDict[str, str] = ConcurrentDict[str, str](),
     last_said: ConcurrentDict[str, str] = ConcurrentDict[str, str](),
     mail: ConcurrentDict[str, SimpleQueue[str]] = ConcurrentDict[str, SimpleQueue[str]](),
     ends: ConcurrentDict[str, Event] = ConcurrentDict[str, Event](),
     claims: ConcurrentDict[str, int] = ConcurrentDict[str, int](),
     gates: ConcurrentDict[str, threading.Lock] = ConcurrentDict[str, threading.Lock]();

def spec_name(spec: AgentSpec) -> str;
def line_of(spec: AgentSpec, halt: Event | None = None) -> str;
def line_free(line: str);
def line_up(line: str) -> bool;
def line_hello(line: str) -> dict[str, any];
def line_send(line: str, how: str, msg: dict[str, any]);
def line_call(line: str, method: str, params: dict[str, any], to: str, tag: str);
def line_ask(
    line: str,
    method: str,
    params: dict[str, any],
    seconds: float,
    halt: Event | None = None,
) -> dict[str, any];
def spec_dir(line: str) -> str;
def line_end(line: str);
def line_why(line: str) -> str;
def keep_line(line: str, how: str, inbox: SimpleQueue[tuple[str, str]]);
def post(to: str, msg: dict[str, any]) -> bool;
def heard_from(line: str, wire: Wire, waits: dict[int, tuple[str, str]], text: str);
def failure(who: str, reply: dict[str, any], ways: list[any]) -> ByError;
