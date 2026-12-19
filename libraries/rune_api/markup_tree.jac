"""Read the HTML text a native JSX element writes into a tree of nodes."""

glob VOID: list[str] = [
    "area",
    "base",
    "br",
    "col",
    "embed",
    "hr",
    "img",
    "input",
    "link",
    "meta",
    "source",
    "track",
    "wbr",
];

obj Node {
    has tag: str,
        attrs: dict[str, str],
        kids: list[Node],
        text: str = "";
}

obj Scan {
    has src: str,
        at: int = 0;
}

def unescape(text: str) -> str;
def skip_space(scan: Scan);
def read_name(scan: Scan) -> str;
def parse_tag(scan: Scan) -> Node;
def parse_nodes(scan: Scan, close: str) -> list[Node];
def parse_markup(src: str) -> Node;
def dump(tree: Node) -> str;
