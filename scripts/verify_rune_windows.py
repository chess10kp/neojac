"""Drive the Rune examples with no display and check what they show and print.

    neojac python -I scripts/verify_rune_windows.py [todo chat inbox ide gallery-events ...]

Each example is built in debug, where Rune's headless flags are, and run with a script of taps and
typing by element id, on Rune's virtual clock. A mark between steps keeps a tree of every element
on screen, which the example's check reads along with what the program printed. The gallery
example has one check per page, in scripts/rune_gallery/<page>.py.
"""
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import traceback

ROOT = Path(__file__).resolve().parent.parent

# Where Rune Kit draws past a box on purpose, which Rune reports as overflow: a split's grab handle
# over its one-point divider, a slider's or colour square's knob centred on an edge, and the columns
# of a rolling label, whose digit slots are padded for italics and roll faces through them.
KIT_OVERLAPS = re.compile(
    r"overflow: \S+/(split-handle-anchor/[\w-]*handle|[\w-]+-(knob|thumb)|([\w-]+)/\3\.\d+(/\S+)?) "
    r"\d\.\dpt (past its parent|unwrapped text past its box)"
)


class Script:
    """Input for one run, a second of the app's clock apart, and the marks whose trees to keep."""

    def __init__(self):
        self.events, self.marks, self.at = [], [], 0.0

    def add(self, **event):
        self.at += 1.0
        self.events.append({"t": self.at, **event})

    def tap(self, key):
        self.add(type="tap", key=key)

    def type(self, text):
        self.add(type="type", text=text, every=0.02)
        self.at += 0.02 * len(text)

    def press(self, name):
        self.add(type="key", name=name)

    def mark(self, name):
        self.add(type="mark", name=name)
        self.marks.append(name)


class Tree:
    """The elements on screen at a mark. Those leaving it are inert, and left out."""

    def __init__(self, data):
        warnings = [w for w in data["warnings"] if not KIT_OVERLAPS.fullmatch(w)]
        if warnings:
            raise AssertionError(f"Rune warned: {warnings}")
        self.elements = [e for e in data["elements"] if not e["inert"]]
        self.title = data.get("title")

    def find(self, key):
        return next((e for e in self.elements if e.get("key") == key), None)

    def texts(self, key=None):
        """The texts on screen, or inside the element of `key`, in order."""
        inside = self.elements
        if key is not None:
            at = self.find(key)
            if at is None:
                raise AssertionError(f"nothing on screen has the id {key!r}")
            inside = [e for e in self.elements if e["path"].startswith(at["path"] + "/")]
        return [e["text"] for e in inside if "text" in e]


def expect(got, wanted, what):
    if got != wanted:
        raise AssertionError(f"{what}: wanted {wanted!r}, got {got!r}")


def todo(script):
    script.mark("start")
    script.tap("item:a")
    script.mark("toggled")
    script.tap("Reverse")
    script.mark("reversed")
    script.tap("Add")
    script.mark("added")
    script.tap("Drop first")
    script.mark("dropped")

    def check(printed, trees):
        rows = {name: [e["label"] for e in tree.elements if e.get("key", "").startswith("item:")]
                for name, tree in trees.items()}
        expect(rows, {"start": ["a:0", "b:0"], "toggled": ["a:1", "b:0"], "reversed": ["b:0", "a:1"],
                      "added": ["b:0", "a:1", "c:0"], "dropped": ["a:1", "c:0"]}, "rows")
        boxes = [e["rect"] for e in trees["start"].elements if e["role"] == "button"]
        expect([(x, w, h) for x, _, w, h in boxes], [(80.0, 160.0, 40.0)] * 5, "button boxes")
        expect([b[1] - a[1] for a, b in zip(boxes, boxes[1:])], [52.0] * 4, "button spacing")
        expect(boxes[0][1] + boxes[-1][1] + 40.0, 240.0, "vertical centring")
        expect(printed, ["+a:0", "+b:0", "-a:0", "+a:1", "+c:0", "-b:0", "-a:1", "-c:0"], "effects")

    return check


def chat(script):
    script.tap("composer")
    script.type("draft for general")
    script.tap("channel:random")
    script.tap("composer")
    script.type("hi random")
    script.press("Enter")
    script.type("second")
    script.tap("send")
    script.mark("random")
    script.tap("mute")
    script.mark("muted")
    script.tap("channel:general")
    script.mark("general")
    script.tap("composer")
    script.press("Enter")  # the draft typed before switching away
    script.mark("sent")
    script.tap("rows/3000/like")  # the message just sent, at the end of the list
    script.tap("rows/3000/like")
    script.mark("liked")

    def check(printed, trees):
        expect("# random" in trees["random"].texts(), True, "random's header")
        expect("second" in trees["random"].texts(), True, "the message sent with the button")
        expect("you: muted" in trees["muted"].texts(), True, "muting")
        expect("# general" in trees["general"].texts(), True, "general's header")
        expect("you: muted" in trees["general"].texts(), True, "the user bar's state across channels")
        expect("draft for general" in trees["sent"].texts(), True, "the draft kept per channel")
        expect("+1  2" in trees["liked"].texts(), True, "the row's likes")
        expect(printed, ["sent to random: hi random", "sent to random: second",
                         "sent to general: draft for general", "liked you: 1", "liked you: 2"], "output")

    return check


def inbox(script):
    script.mark("start")
    script.tap("channel:random")
    script.mark("random")
    script.tap("receive")  # to random, which is open
    script.mark("received")
    script.tap("receive")  # to help, which is not
    script.mark("counted")
    script.tap("channel:help")
    script.mark("help")

    def check(printed, trees):
        badges = {name: {c: tree.texts(f"channel:{c}")[1:] for c in ("general", "random", "help")}
                  for name, tree in trees.items()}
        expect(badges, {"start": {"general": [], "random": ["2"], "help": ["2"]},
                        "random": {"general": [], "random": [], "help": ["2"]},
                        "received": {"general": [], "random": [], "help": ["2"]},
                        "counted": {"general": [], "random": [], "help": ["3"]},
                        "help": {"general": [], "random": [], "help": []}}, "unseen badges")
        expect("post 1" in trees["received"].texts(), True, "a post to the open channel")
        expect("post 2" in trees["help"].texts(), True, "a post to a channel opened later")
        expect(printed, [], "output")

    return check


def ide(script):
    script.tap("file:src/main.jac")
    script.tap("editor:src/main.jac")
    script.type("abc")
    script.tap("save")
    script.tap("file:src/util.jac")
    script.tap("editor:src/util.jac")
    script.type("de")
    script.mark("edited")
    script.tap("file:src/main.jac")
    script.tap("save")  # main.jac kept its own text while util.jac was edited
    script.mark("saved")
    script.tap("src/section-header")  # the folder's header; the title has one too
    script.mark("closed")
    script.tap("src/section-header")
    script.mark("open")
    script.tap("find-toggle")
    script.tap("find")
    script.type("rune")
    script.mark("found")
    script.tap("find-toggle")
    script.tap("find-toggle")
    script.mark("refound")

    def check(printed, trees):
        expect("src/util.jac *" in trees["edited"].texts("tabs"), True, "the unsaved tab's mark")
        expect("src/main.jac" in trees["saved"].texts("tabs"), True, "the saved tab")
        expect("src/util.jac *" in trees["saved"].texts("tabs"), True, "the other tab stays unsaved")
        expect(trees["closed"].find("file:src/main.jac"), None, "the closed folder's files")
        expect(trees["open"].find("file:src/main.jac") is not None, True, "the reopened folder's files")
        expect("1 matches" in trees["found"].texts(), True, "the find bar's count")
        expect("type to search" in trees["refound"].texts(), True, "a removed find box's text")
        size = len('with entry {\n    print(greet("rune"));\n}\n') + 3
        expect(printed, [f"saved src/main.jac: {size} characters"] * 2, "saves")

    return check


def gallery(path):
    """The scenario of one gallery page, scripts/rune_gallery/<app>/<page>.py: open the page's tab
    in that app, then run the file's `page`."""
    spec = importlib.util.spec_from_file_location(f"rune_gallery_{path.stem}", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)

    def scenario(script):
        script.tap(f"tab:{path.stem}")
        return module.page(script, expect)

    return scenario


# Each scenario's example, the app of it to build and what to do. The gallery is several apps so that
# each build stays within a CI runner's memory.
SCENARIOS = {name: (name, name, check) for name, check in
             {"todo": todo, "chat": chat, "inbox": inbox, "ide": ide}.items()}
SCENARIOS.update({f"gallery-{path.stem}": ("gallery", path.parent.name, gallery(path))
                  for path in sorted((ROOT / "scripts" / "rune_gallery").glob("*/*.py"))})


def build(neojac, example, app, builds):
    """Builds `app` of example `rune_<example>`, once however many scenarios run it."""
    binary = builds / f"{example}-{app}"
    if not binary.exists():
        built = subprocess.run([neojac, "build", app, "-o", str(binary)],
                               cwd=ROOT / "examples" / f"rune_{example}", capture_output=True, text=True)
        if built.returncode != 0:
            raise AssertionError(f"build failed:\n{built.stdout}{built.stderr}")
    return binary


def run(neojac, name, builds, work):
    """Runs scenario `name` against its example and checks it."""
    example, app, scenario = SCENARIOS[name]
    binary = build(neojac, example, app, builds)
    script = Script()
    check = scenario(script)
    (work / "script.json").write_text(json.dumps(script.events))
    marks = ",".join(f"mark:{mark}" for mark in script.marks)
    ran = subprocess.run(
        [binary, "--script", work / "script.json", "--tree", work / "tree.json", "--tree-at", marks],
        capture_output=True, text=True, timeout=120,
    )
    # Rune's own frame statistics go to stderr, each line starting "rune:".
    errors = [line for line in ran.stderr.splitlines() if not line.startswith("rune:")]
    if ran.returncode != 0 or errors:
        raise AssertionError(f"exit {ran.returncode}:\n{ran.stderr}")
    trees = {mark: Tree(json.loads((work / f"tree.{i}.json").read_text())) for i, mark in enumerate(script.marks)}
    check(ran.stdout.splitlines(), trees)


def main():
    names = sys.argv[1:] or list(SCENARIOS)
    unknown = [name for name in names if name not in SCENARIOS]
    if unknown:
        sys.exit(f"no window check for {', '.join(unknown)}; there is one for {', '.join(SCENARIOS)}")
    neojac = os.environ.get("NEOJAC_EXE") or shutil.which("neojac")
    if not neojac:
        sys.exit("no neojac: run this as `neojac python -I scripts/verify_rune_windows.py`")
    failed = 0
    with tempfile.TemporaryDirectory(prefix="rune-builds-") as builds:
        for name in names:
            with tempfile.TemporaryDirectory(prefix=f"rune-{name}-") as work:
                try:
                    run(neojac, name, Path(builds), Path(work))
                    print(f"ok    {name}", flush=True)
                except AssertionError as error:
                    failed += 1
                    print(f"FAIL  {name}: {error}", flush=True)
                except Exception:
                    failed += 1
                    print(f"FAIL  {name}:\n{traceback.format_exc()}", flush=True)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
