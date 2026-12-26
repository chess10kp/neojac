"""The standard `agent` plugin: a coding agent over the Agent Client Protocol, with a
session for each key.

The thread that asks for a task reads its updates, answers what the agent asks through
the task's `allow`, and runs the program's tools. Two tasks with one key run one after
the other. A program ends when no key has a session with it.
"""

import json;
import os;
import secrets;
import threading;
import time;
import from queue { Empty, SimpleQueue }
import from threading { ConcurrentDict, Event, Shared }
import from acpwire { ACP_AUTH_REQUIRED, message_of, permitted }
import from agent.contract { AgentSpec, Approval, Task, Worker }
import from common.contract {
    ByEnd,
    ByError,
    ByEvent,
    ByEventKind,
    ByUsage,
    Host,
    Part,
    PartKind,
    Reads,
    Running,
}

glob SESSION_SECONDS: float = 120.0,
     SETTING_SECONDS: float = 30.0,
     SIGN_IN_SECONDS: float = 600.0,
     CANCEL_SECONDS: float = 10.0;

obj Step {
    has name: str = "",
        kind: str = "",
        title: str = "",
        args: dict[str, any] = {},
        paths: list[str] = [],
        ours: bool = False,
        shown: bool = False,
        done: bool = False;
}

obj Session {
    has line: str = "",
        id: str = "",
        offers: str = "[]",
        shelf: str = "",
        told: str = "",
        options: str = "[]",
        cost: float = 0.0,
        model: str = "";

    def at -> str;
}

glob sessions: ConcurrentDict[str, Shared[Session]] = ConcurrentDict[str, Shared[Session]](),
     keyed: ConcurrentDict[str, str] = ConcurrentDict[str, str](),
     turns: ConcurrentDict[str, threading.Lock] = ConcurrentDict[str, threading.Lock]();

def recalled(key: str) -> Session | None;
def kept(key: str, s: Session);
def drop_session(key: str);
def cancel_note(sid: str) -> dict[str, any];
def paths_of(call: dict[str, any]) -> list[str];

obj AcpWorker(Worker) {
    has command: list[str] = [],
        dir: str = "",
        env: dict[str, str] = {},
        mode: str = "default",
        seconds: float = 600.0;

    def open(host: dyn Host);
    def whole(spec: AgentSpec) -> AgentSpec;
    def ready(spec: AgentSpec, halt: Event | None = None) -> str;
    def session_on(task: Task, line: str) -> Session;
    def claimed(key: str, s: Session) -> bool;
    def settled(task: Task) -> Session;
    def opened(task: Task) -> Session;
    def tune(s: Session, task: Task);
    def heard(s: Session, steps: dict[str, Step], u: dict[str, any]) -> list[ByEvent];
    def step(s: Session, steps: dict[str, Step], u: dict[str, any]) -> list[ByEvent];
    def answer(s: Session, steps: dict[str, Step], msg: dict[str, any], task: Task);
    def quiet(s: Session, room: SimpleQueue[str]);
    def prompt(s: Session, tag: str, parts: list[Part]);
    def used(s: Session, replies: list[dict[str, any]], before: float) -> ByUsage;

    def work(task: Task) -> Iterator[ByEvent];
    def connect(task: Task);
    def reads(spec: AgentSpec) -> Reads;
    def session_of(key: str) -> str;
    def models(key: str) -> list[tuple[str, str]];
    def sign_in(spec: AgentSpec, by_key: bool) -> bool;
    def forget(key: str);
    def close(spec: AgentSpec);
}
