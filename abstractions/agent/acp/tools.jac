"""The program's own tools, offered to an agent by a server on this machine.

Each session has a key of its own. A call is put in the mailbox of the task that is
running, which runs the tool on the thread that asked for the task.
"""

import json;
import secrets;
import threading;
import from http.server { BaseHTTPRequestHandler, ThreadingHTTPServer }
import from queue { Empty, SimpleQueue }
import from threading { ConcurrentDict, ConcurrentList }
import from common.contract { OfferedTool, Part, PartKind }

glob TOOL_ASKED: str = "program/tool";

glob tool_lists: ConcurrentDict[str, str] = ConcurrentDict[str, str](),
     tool_rooms: ConcurrentDict[str, SimpleQueue[str]] = ConcurrentDict[str, SimpleQueue[str]](),
     tool_waits: ConcurrentDict[str, SimpleQueue[str]] = ConcurrentDict[str, SimpleQueue[str]](),
     door_lock: threading.Lock = threading.Lock(),
     door: ConcurrentList[int] = ConcurrentList[int]();

obj Door(BaseHTTPRequestHandler) {
    def do_POST;
    def do_GET;
    def log_message(format: str, *args: any);
    def say(code: int, body: str);
    def run_tool(key: str, msg: dict[str, any]);
}

def door_port -> int;
def serve_door(up: SimpleQueue[int]);
def served(listed: str, msg: dict[str, any]) -> dict[str, any];
def offer_tools(tools: list[OfferedTool]) -> str;
def withdraw_tools(key: str);
def tool_servers(key: str) -> list[dict[str, any]];
def tool_reply(key: str, name: str, args: any, beat: Callable[[], None]) -> str;
def tool_result(text: str, failed: bool, parts: list[Part] = []) -> str;
def tool_done(ticket: str, text: str, failed: bool, parts: list[Part] = []);
def is_own(names: list[str], u: dict[str, any], by_title: bool) -> bool;
