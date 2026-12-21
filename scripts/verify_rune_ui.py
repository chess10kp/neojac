"""Drive the chat and IDE examples with real X11 input and check what they print and draw."""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile
import time

from verify_rune_todo import png_dimensions, png_pixels


def command(*args):
    return subprocess.check_output(args, timeout=30, text=True).strip()


class App:
    def __init__(self, binary, out):
        env = dict(os.environ, XDG_SESSION_TYPE="x11", RUNE_PERF_WARN="0")
        for name in ("WAYLAND_DISPLAY", "WAYLAND_SOCKET", "RUNE_PROBE_CLOSE"):
            env.pop(name, None)
        self.out = out
        self.log = out / "stdout"
        self.errors = out / "stderr"
        self.process = subprocess.Popen([binary], env=env, stdout=self.log.open("w"),
                                        stderr=self.errors.open("w"))
        deadline = time.monotonic() + 20
        while time.monotonic() < deadline and self.process.poll() is None:
            found = subprocess.run(["xdotool", "search", "--onlyvisible", "--pid", str(self.process.pid)],
                                   capture_output=True, text=True, timeout=3).stdout.split()
            if found:
                self.window = found[-1]
                command("xdotool", "windowfocus", self.window)
                time.sleep(1)
                return
            time.sleep(.05)
        raise RuntimeError(("no window", self.errors.read_text()))

    def click(self, x, y):
        command("xdotool", "mousemove", "--window", self.window, str(x), str(y))
        time.sleep(.2)
        command("xdotool", "click", "1")
        time.sleep(.5)

    def type(self, text):
        command("xdotool", "type", "--delay", "20", text)
        time.sleep(.5)

    def key(self, name):
        command("xdotool", "key", name)
        time.sleep(.5)

    def region(self, left, top, right, bottom):
        # Widgets highlight under the pointer, so park it on empty space before comparing pixels.
        command("xdotool", "mousemove", "--window", self.window, "600", "300")
        time.sleep(.5)
        path = self.out / "shot.png"
        command("scrot", "-w", self.window, "-o", str(path))
        width, _ = png_dimensions(path)
        pixels = png_pixels(path)
        return b"".join(pixels[(y * width + left) * 3:(y * width + right) * 3] for y in range(top, bottom))

    def close(self, expected):
        alive = self.process.poll() is None
        self.process.kill()
        self.process.wait()
        printed = self.log.read_text().splitlines()
        if not alive or printed != expected or self.errors.read_text():
            raise RuntimeError((alive, printed, self.errors.read_text()))


def chat(app):
    composer, send = (450, 574), (860, 574)
    general, random = (60, 61), (60, 93)
    user_bar = (0, 560, 200, 600)

    app.click(*composer)
    app.type("draft for general")
    app.click(*random)
    app.click(*composer)
    app.type("hi random")
    app.key("Return")
    app.type("second")
    app.click(*send)
    online = app.region(*user_bar)
    app.click(164, 580)  # Mute
    muted = app.region(*user_bar)
    assert muted != online, "mute did not redraw"
    app.click(*general)
    assert app.region(*user_bar) == muted, "the user bar lost its state on a channel switch"
    app.click(*composer)
    app.key("Return")  # the draft typed before switching away
    like = (261, 515)  # inside the list row of the message just sent
    app.click(*like)
    app.click(*like)
    app.close(["sent to random: hi random", "sent to random: second",
               "sent to general: draft for general", "liked you: 1", "liked you: 2"])


def ide(app):
    main_file, util_file, folder = (55, 74), (50, 98), (34, 49)
    editor, find, save, find_box = (500, 450), (810, 17), (866, 17), (340, 54)
    tree = (0, 0, 200, 200)
    bar = (200, 36, 900, 72)

    app.click(*main_file)
    app.click(*editor)
    app.type("abc")
    app.click(*save)
    app.click(*util_file)
    app.click(*editor)
    app.type("de")
    app.click(*main_file)
    app.click(*save)  # main.jac kept its own text while util.jac was edited

    open_tree = app.region(*tree)
    app.click(*folder)
    assert app.region(*tree) != open_tree, "the folder did not close"
    app.click(*folder)
    assert app.region(*tree) == open_tree, "the folder did not reopen"

    app.click(*find)
    empty = app.region(*bar)
    app.click(*find_box)
    app.type("rune")
    assert app.region(*bar) != empty, "the find bar did not redraw"
    app.click(*find)
    app.click(*find)
    assert app.region(*bar) == empty, "a removed find box kept its text"

    text = len('with entry {\n    print(greet("rune"));\n}\n') + 3
    app.close([f"saved src/main.jac: {text} characters"] * 2)


if __name__ == "__main__":
    scenarios = {"chat": chat, "ide": ide}
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scenario", choices=scenarios)
    parser.add_argument("binary", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="rune-ui-") as out:
        scenarios[args.scenario](App(args.binary.resolve(), Path(out)))
    print(f"{args.scenario}: ok")
