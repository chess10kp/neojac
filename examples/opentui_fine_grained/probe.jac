"""Instrumented view for test.py. Stderr records actual evaluations."""
import os;
import from tui { Box, Text, Signal, bind, run }

def note(msg: str) -> None {
    os.write(2, (msg + "\n").encode("utf-8"));
}

def probe -> None {
    a = Signal[int](0);
    b = Signal[int](0);
    left = Signal[bool](True);
    shown = Signal[bool](True);

    def first -> int {
        note("first");
        return a.value;
    }
    def second -> int {
        note("second");
        return b.value;
    }
    def chosen -> int {
        note("chosen");
        return a.value if left.value else b.value;
    }
    def gate -> bool {
        note("gate");
        return shown.value;
    }
    def View -> Markup {
        note("root");
        return <Box>
            <Text>A {bind(first)} B {bind(second)}</Text>
            <Text visible={gate}>Selected {bind(chosen)}</Text>
        </Box>;
    }
    def key(s: str) -> None {
        note(f"key {s}");
        if s == "a" {
            a.value += 1;
        } elif s == "b" {
            b.value += 1;
        } elif s == "x" {
            left.value = not left.value;
        } elif s == "h" {
            shown.value = not shown.value;
        } elif s == "n" {
            a.value = a.value;
        } elif s == "m" {
            a.value += 1;
            a.value += 1;
            b.value += 1;
        }
    }
    run(View, key);
}

with entry {
    probe();
}
