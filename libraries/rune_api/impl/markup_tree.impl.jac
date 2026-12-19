impl unescape(text: str) -> str {
    out = text.replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"");
    out = out.replace("&#39;", "'").replace("&#x27;", "'").replace("&apos;", "'");
    return out.replace("&amp;", "&");
}

impl skip_space(scan: Scan) {
    while scan.at < len(scan.src) and scan.src[scan.at] in " \t\r\n" {
        scan.at += 1;
    }
}

impl read_name(scan: Scan) -> str {
    start = scan.at;
    while scan.at < len(scan.src) and scan.src[scan.at] not in " \t\r\n/>=" {
        scan.at += 1;
    }
    return scan.src[start:scan.at];
}

impl parse_tag(scan: Scan) -> Node {
    scan.at += 1;
    name = read_name(scan);
    if name == "" {
        raise ValueError("markup: a tag has no name at " + str(scan.at));
    }
    attrs: dict[str, str] = {};
    while True {
        skip_space(scan);
        if scan.at >= len(scan.src) {
            raise ValueError("markup: tag <" + name + "> is not closed");
        }
        if scan.src[scan.at] == "/" {
            scan.at += 1;
            skip_space(scan);
            if scan.at >= len(scan.src) or scan.src[scan.at] != ">" {
                raise ValueError("markup: stray / in <" + name + ">");
            }
            scan.at += 1;
            return Node(name, attrs, [], "");
        }
        if scan.src[scan.at] == ">" {
            scan.at += 1;
            break;
        }
        key = read_name(scan);
        if key == "" {
            raise ValueError("markup: bad attribute in <" + name + "> at " + str(scan.at));
        }
        value = "";
        if scan.at < len(scan.src) and scan.src[scan.at] == "=" {
            scan.at += 1;
            if scan.at >= len(scan.src) or scan.src[scan.at] != "\"" {
                raise ValueError("markup: attribute " + key + " is not quoted");
            }
            scan.at += 1;
            end = scan.src.find("\"", scan.at);
            if end < 0 {
                raise ValueError("markup: attribute " + key + " is not closed");
            }
            value = unescape(scan.src[scan.at:end]);
            scan.at = end + 1;
        }
        attrs[key] = value;
    }
    if name in VOID {
        return Node(name, attrs, [], "");
    }
    return Node(name, attrs, parse_nodes(scan, name), "");
}

impl parse_nodes(scan: Scan, close: str) -> list[Node] {
    kids: list[Node] = [];
    while scan.at < len(scan.src) {
        if scan.src[scan.at] != "<" {
            end = scan.src.find("<", scan.at);
            if end < 0 {
                end = len(scan.src);
            }
            words = unescape(scan.src[scan.at:end]).strip();
            scan.at = end;
            if words != "" {
                kids.append(Node("#text", {}, [], words));
            }
            continue;
        }
        if scan.src.startswith("<!", scan.at) {
            end = scan.src.find(">", scan.at);
            scan.at = end + 1;
            continue;
        }
        if scan.src.startswith("</", scan.at) {
            end = scan.src.find(">", scan.at);
            name = scan.src[scan.at + 2:end].strip();
            if name != close {
                raise ValueError("markup: </" + name + "> closes <" + close + ">");
            }
            scan.at = end + 1;
            return kids;
        }
        kids.append(parse_tag(scan));
    }
    if close != "" {
        raise ValueError("markup: <" + close + "> is not closed");
    }
    return kids;
}

impl parse_markup(src: str) -> Node {
    scan = Scan(src, 0);
    kids = parse_nodes(scan, "");
    if len(kids) != 1 {
        raise ValueError("markup: expected one root element, found " + str(len(kids)));
    }
    return kids[0];
}

impl dump(tree: Node) -> str {
    if tree.tag == "#text" {
        return "'" + tree.text + "'";
    }
    parts = [k + "=" + tree.attrs[k] for k in tree.attrs];
    inner = ",".join([dump(kid) for kid in tree.kids]);
    return tree.tag + "[" + " ".join(parts) + "](" + inner + ")";
}
