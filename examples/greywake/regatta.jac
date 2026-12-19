"""Time trials with a shared starting signal and a server-owned input history."""

import secrets;
import threading;
import time;

glob ROOM_LIMIT: int = 32,
     SEATS: int = 4,
     TICKS: int = 36000,
     HEARTBEAT: int = 30,
     CUTOFF: float = 0.5,
     ROOMS: dict[str, Race] = {},
     GUARD: threading.Lock = threading.Lock();

obj Seat {
    has code: str = "",
        ticket: str = "",
        index: int = -1,
        error: str = "";
}

obj Packet {
    has phase: str,
        tick: int = 0,
        streams: list[list[int]] = [],
        lanes: list[int] = [],
        error: str = "";
}

obj Player {
    has ticket: str,
        heard: float,
        move: int = 0,
        inputs: list[int] = [];
}

obj Race {
    has code: str,
        started: float = 0.0,
        sailors: list[Player] = [];

    def board(now: float) -> Seat;
    def poll(ticket: str, offset: int, move: int, action: str, now: float) -> Packet;
    def advance(now: float) -> int;
    def stale(now: float) -> bool;
}

def:pub board_race(code: str) -> Seat;
def:pub race_inputs(
    code: str, ticket: str, offset: int, move: int, action: str
) -> Packet;
