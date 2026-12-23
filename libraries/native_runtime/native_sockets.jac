"""Descriptor waits and delayed jobs for the native scheduler."""

import asyncio;
import math;
import os;
import socket;

def:priv socket_fd(stream: socket.socket) -> int;
async def:priv deadline_wake(s: UiScheduler, until: float);
async def:priv transfer(
    s: UiScheduler, stream: socket.socket, limit: int, data: bytes, timeout: float
) -> bytes;
async def recv_socket(
    s: UiScheduler, stream: socket.socket, limit: int, timeout: float
) -> bytes;
async def send_socket(
    s: UiScheduler, stream: socket.socket, data: bytes, timeout: float
);
