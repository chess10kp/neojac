"""Measure XTest click to changed client pixels on a 24-bit RGB Xvfb display."""
import ctypes as C
import hashlib
import time


def measure(window, width, height, previous):
    x11 = C.CDLL("libX11.so.6")
    test = C.CDLL("libXtst.so.6")
    for fn, result, args in (
        (x11.XOpenDisplay, C.c_void_p, [C.c_char_p]),
        (x11.XCloseDisplay, C.c_int, [C.c_void_p]),
        (x11.XGetImage, C.c_void_p, [C.c_void_p, C.c_ulong, C.c_int, C.c_int,
                                     C.c_uint, C.c_uint, C.c_ulong, C.c_int]),
        (x11.XGetPixel, C.c_ulong, [C.c_void_p, C.c_int, C.c_int]),
        (x11.XDestroyImage, C.c_int, [C.c_void_p]),
        (x11.XFlush, C.c_int, [C.c_void_p]),
        (test.XTestFakeButtonEvent, C.c_int, [C.c_void_p, C.c_uint, C.c_int, C.c_ulong]),
    ):
        fn.restype, fn.argtypes = result, args
    display = x11.XOpenDisplay(None)
    if not display:
        raise RuntimeError("could not open X11 display")

    def snapshot():
        image = x11.XGetImage(display, window, width // 2 - 14, height // 2 - 12,
                              28, 24, 0xFFFFFF, 2)  # ZPixmap
        observed = time.monotonic_ns()
        if not image:
            raise RuntimeError("could not read caption")
        try:
            rgb = b"".join(x11.XGetPixel(image, x, y).to_bytes(3, "big")
                           for y in range(24) for x in range(28))
            return observed, hashlib.sha256(rgb).hexdigest()
        finally:
            x11.XDestroyImage(image)

    try:
        if snapshot()[1] != previous:
            raise RuntimeError("X11 readback differs from screenshot before input")
        start = time.monotonic_ns()
        for pressed in (1, 0):
            if not test.XTestFakeButtonEvent(display, 1, pressed, 0):
                raise RuntimeError("XTest click failed")
        x11.XFlush(display)
        reads = 0
        while time.monotonic_ns() - start < 6_000_000_000:
            observed, caption = snapshot()
            reads += 1
            if caption != previous:
                return {"elapsed_ns": observed - start, "reads": reads, "caption_sha256": caption}
            time.sleep(.001)
        raise RuntimeError("no response to XTest click")
    finally:
        x11.XCloseDisplay(display)
