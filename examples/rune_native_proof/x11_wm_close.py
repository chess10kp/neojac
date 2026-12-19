"""Send EWMH _NET_CLOSE_WINDOW to the WM, without destroying the client."""
import ctypes as C
import sys


class ClientMessage(C.Structure):
    _fields_ = [("type", C.c_int), ("serial", C.c_ulong), ("send_event", C.c_int),
                ("display", C.c_void_p), ("window", C.c_ulong),
                ("message_type", C.c_ulong), ("format", C.c_int), ("data", C.c_long * 5)]


class Event(C.Union):
    _fields_ = [("client", ClientMessage), ("pad", C.c_long * 24)]


def send(client):
    x11 = C.CDLL("libX11.so.6")
    for name, result, args in (
        ("XOpenDisplay", C.c_void_p, [C.c_char_p]),
        ("XDefaultRootWindow", C.c_ulong, [C.c_void_p]),
        ("XInternAtom", C.c_ulong, [C.c_void_p, C.c_char_p, C.c_int]),
        ("XSendEvent", C.c_int, [C.c_void_p, C.c_ulong, C.c_int, C.c_long, C.POINTER(Event)]),
        ("XSync", C.c_int, [C.c_void_p, C.c_int]),
        ("XCloseDisplay", C.c_int, [C.c_void_p]),
    ):
        fn = getattr(x11, name)
        fn.restype, fn.argtypes = result, args
    display = x11.XOpenDisplay(None)
    if not display:
        raise RuntimeError("could not open X11 display")
    try:
        event = Event()
        event.client = ClientMessage(33, 0, 0, display, client,
                                     x11.XInternAtom(display, b"_NET_CLOSE_WINDOW", 0),
                                     32, (C.c_long * 5)(0, 2))  # CurrentTime, pager source
        mask = (1 << 19) | (1 << 20)  # SubstructureNotify | SubstructureRedirect
        if not x11.XSendEvent(display, x11.XDefaultRootWindow(display), 0, mask, C.byref(event)):
            raise RuntimeError("XSendEvent failed")
        x11.XSync(display, 0)
    finally:
        x11.XCloseDisplay(display)
    print(f"sent _NET_CLOSE_WINDOW to root for client {client:#x}")


if __name__ == "__main__":
    send(int(sys.argv[1], 0))
