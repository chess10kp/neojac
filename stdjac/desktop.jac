"""`show()`: an app's page in a window of its own, with the app's server started as a
program beside it."""

import os;
import socket;
import subprocess;
import sys;
import threading;
import webwindow;

glob DEV_PAGE: str = "JAC_DEV_PAGE",
     SERVES_WINDOW: str = "JAC_SERVES_WINDOW",
     SERVER_SAYS: float = 5.0,
     SERVER_ENDS: float = 10.0;

obj Link {
    has sock: any,
        kept: bytes = b"";

    def line -> str | None;
}

obj Server {
    has child: subprocess.Popen,
        link: Link | None,
        at: str = "",
        again: bool = False,
        closing: bool = False,
        gone: bool = False,
        held: any = threading.Lock();

    def watch;
    def end;
}

def:pub show(path: str = "", args: list[str] | None = None);
def started(app: str, args: list[str]) -> Server;
def heard(ear: any, token: str, child: subprocess.Popen) -> Link | None;
def ended(app: str, status: int);
def again_here;

glob _shown: list[bool] = [],
     _window_host: bool = register_window_host(
         WindowHost(show=lambda (path: str) { show(path); })
     );
