"""One coding agent's process, spoken to over the Agent Client Protocol.

Its messages in the order they came, calls, notes and answers, and what it wrote to its
standard error. A `Wire` has one owner, the thread that starts it. A thread of its own
reads the agent's standard output and puts each line in `inbox`, marked `WIRE_SAID`. A
program that asks from other threads puts its own marks there, so the owner waits in one
place for the agent and for them. `stop` ends the agent and every process it started,
and returns once they are gone.
"""

import json;
import os;
import subprocess;
import tempfile;
import threading;
import from queue { Empty, SimpleQueue }

glob ACP_VERSION: int = 1,
     ACP_SAID_KEPT: int = 1200,
     ACP_NO_METHOD: int = -32601,
     ACP_AUTH_REQUIRED: int = -32000;

glob WIRE_SAID: str = "said",
     WIRE_ENDED: str = "ended";

obj Wire {
    has child: subprocess.Popen | None = None,
        tree: int = 0,
        out: int = -1,
        inbox: SimpleQueue[tuple[str, str]] = SimpleQueue[tuple[str, str]](),
        ended: bool = False,
        asked: int = 0,
        errors: str = "",
        read: int = 0;

    def start(command: list[str], env: dict[str, str], cwd: str) -> bool;
    def attach(inp: int, out: int);
    def running -> bool;
    def put(msg: dict[str, any]);
    def call(method: str, params: dict[str, any]) -> int;
    def note(method: str, params: dict[str, any]);
    def answer(id: any, result: any);
    def refuse(id: any, code: int, said: str);
    def next(seconds: float | None) -> tuple[str, str] | None;
    def take(seconds: float) -> dict[str, any] | None;
    def said -> str;
    def says -> str;
    def stop;
}

def read_lines(inp: int, inbox: SimpleQueue[tuple[str, str]]);
def permitted(options: any, allow: bool) -> dict[str, any];
def message_of(text: str) -> dict[str, any] | None;
