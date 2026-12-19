#!/usr/bin/env python3
"""Lower the Rune proofs' opt-in `jsx! <...>` expressions to Jac calls."""

import argparse
from pathlib import Path
import re


# tag -> (Jac factory, attributes in positional order, required child tags)
TAGS = {
    "Counter": ("counter_desc", (), ("Label", "Button")),
    "Label": ("label_desc", ("caption", "changed"), ()),
    "Button": ("button_desc", ("key", "caption", "handler"), ()),
    "Lifecycle": ("lifecycle_desc", ("rows",), ("LifecycleControl",)),
    "LifecycleControl": ("control_desc", ("caption", "changed", "handler"), ()),
    "LifecycleRow": ("row_desc", ("key", "caption", "changed", "handler"), ()),
}
NAME = re.compile(r"[A-Za-z_][A-Za-z_0-9]*")
OPT_IN = re.compile(r"(?<!\w)jsx!\s*(?=<)")
SPACE = re.compile(r"\s*")
STRING = re.compile(r'''(?:(?<!\w)(rb|br|r|b|f))?("""|\x27\x27\x27|"|\x27)''')


class LoweringError(ValueError):
    pass


class Lowerer:
    def __init__(self, source, filename):
        self.source = source
        self.filename = filename
        self.pos = 0

    def fail(self, message, pos=None):
        pos = self.pos if pos is None else pos
        line = self.source.count("\n", 0, pos) + 1
        column = pos - self.source.rfind("\n", 0, pos)
        raise LoweringError(f"{self.filename}:{line}:{column}: {message}")

    def take(self, token):
        if self.source.startswith(token, self.pos):
            self.pos += len(token)
            return True
        return False

    def expect(self, token):
        if not self.take(token):
            self.fail(f"expected {token!r}")

    def space(self):
        start = self.pos
        self.pos = SPACE.match(self.source, start).end()
        return self.pos != start

    def name(self):
        match = NAME.match(self.source, self.pos)
        if not match:
            self.fail("expected a tag or attribute name")
        self.pos = match.end()
        return match.group()

    def skip_literal_or_comment(self):
        """Advance across a Jac literal or comment without rewriting it."""
        start = self.pos
        if self.take("#*"):
            end = self.source.find("*#", self.pos)
            if end < 0:
                self.fail("unterminated Jac block comment", start)
            self.pos = end + 2
            return True
        ch = self.source[self.pos]
        if ch == "#":
            end = self.source.find("\n", self.pos)
            self.pos = len(self.source) if end < 0 else end
            return True
        match = STRING.match(self.source, self.pos)
        if not match:
            return False
        prefix, quote = match.groups()
        self.pos = match.end()
        while self.pos < len(self.source):
            if self.take(quote):
                return True
            if prefix == "f":
                if self.take("{{") or self.take("}}"):
                    continue
                if self.take("{"):
                    self.skip_interpolation()
                    continue
            self.pos += 2 if self.source[self.pos] == "\\" and "r" not in (prefix or "") else 1
        self.fail("unterminated Jac string", start)

    def skip_interpolation(self):
        depth = 1
        while self.pos < len(self.source):
            if self.skip_literal_or_comment():
                continue
            ch = self.source[self.pos]
            self.pos += 1
            depth += (ch == "{") - (ch == "}")
            if depth == 0:
                return
        self.fail("unterminated Jac f-string interpolation")

    def expression(self):
        self.expect("{")
        start = self.pos
        delimiters = []
        has_code = False
        while self.pos < len(self.source):
            ch = self.source[self.pos]
            if ch == "}" and not delimiters:
                if not has_code:
                    self.fail("empty attribute expression", start)
                expr = self.source[start:self.pos]
                self.pos += 1
                return f"({expr})"
            has_code |= not ch.isspace() and ch != "#"
            if self.skip_literal_or_comment():
                continue
            if OPT_IN.match(self.source, self.pos):
                self.fail("JSX is not supported inside attribute expressions")
            if ch in "([{":
                delimiters.append({"(": ")", "[": "]", "{": "}"}[ch])
            elif ch in ")]}":
                if not delimiters or ch != delimiters.pop():
                    self.fail(f"mismatched delimiter {ch!r} in attribute expression")
            elif ch == "," and not delimiters:
                self.fail("expected one Jac expression; parenthesize a tuple")
            self.pos += 1
        self.fail("unterminated attribute expression", start)

    def element(self, expected=None):
        start = self.pos
        self.expect("<")
        tag = self.name()
        if tag not in TAGS:
            self.fail(f"unsupported JSX tag <{tag}>", start)
        if expected and tag != expected:
            self.fail(f"expected <{expected}> child, got <{tag}>", start)
        factory, attrs, children = TAGS[tag]
        args = []
        for attr in attrs:
            if not self.space() or not NAME.match(self.source, self.pos):
                self.fail(f"expected attribute {attr!r} on <{tag}>")
            actual = self.name()
            if actual != attr:
                self.fail(f"expected attribute {attr!r} on <{tag}>, got {actual!r}")
            self.space()
            self.expect("=")
            self.space()
            args.append(self.expression())
        self.space()
        end = ">" if children else "/>"
        if not self.take(end):
            self.fail(f"expected {end!r} after <{tag}> attributes")
        if children:
            for child in children:
                self.space()
                args.append(self.element(child))
            self.space()
            self.expect(f"</{tag}>")
        return f"{factory}({', '.join(args)})"

    def lower(self):
        output = []
        start = 0
        while self.pos < len(self.source):
            if self.skip_literal_or_comment():
                continue
            opt_in = OPT_IN.match(self.source, self.pos)
            if not opt_in:
                self.pos += 1
                continue
            marker = self.pos
            output.append(self.source[start:marker])
            self.pos = opt_in.end()
            call = self.element()
            output.append(call)
            # Keep subsequent Jac line numbers even when tag layout collapses.
            output.append("\n" * (self.source.count("\n", marker, self.pos) - call.count("\n")))
            start = self.pos
        output.append(self.source[start:])
        return "".join(output)


def lower(source, filename="<input>"):
    return Lowerer(source, filename).lower()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("-o", "--output", type=Path, required=True)
    args = parser.parse_args()
    try:
        if args.source.resolve() == args.output.resolve():
            raise ValueError("source and output must be different files")
        args.output.write_bytes(lower(args.source.read_bytes().decode(), args.source).encode())
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
